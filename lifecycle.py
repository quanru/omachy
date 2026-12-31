"""Track successful desktop transactions independently of legacy backups."""
import difflib
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def checksum(path):
    if path.is_symlink() or path.resolve() != path.absolute():
        raise RuntimeError(f"Unsafe path: {path.name}")
    if not path.exists():
        return None
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def dependencies():
    from diagnostics import available, PACKAGES
    required = json.loads(Path(__file__).with_name("features.yaml").read_text())["requires"]
    packages = {PACKAGES.get(dep, dep) for dep in required if not available(dep)}
    pinyin = "file:/usr/share/fcitx5/inputmethod/pinyin.conf"
    if not available(pinyin):
        packages.add("fcitx5-chinese-addons")
    if packages:
        print("Installing required packages:", *sorted(packages), flush=True)
        subprocess.run(["omarchy-pkg-add", *sorted(packages)], check=True)
        if any(not available(dep) for dep in [*required, pinyin]):
            raise RuntimeError("Dependencies still missing. Run ./setup --doctor.")


def show_diff(name, current, staged):
    from sync_config import FILES, SENSITIVE
    if name not in FILES.values():
        print("  Merged, generated or private file. Contents omitted.")
        return
    try:
        before = current.read_text().splitlines() if current.exists() else []
        after = staged.read_text().splitlines()
    except UnicodeError:
        print("  Binary difference")
        return
    for line in difflib.unified_diff(before, after, "desktop/" + name, "staged/" + name, lineterm=""):
        print(line[0] + " [redacted]" if SENSITIVE.search(line) else line)


class History:
    def __init__(self, home, state):
        self.home = home
        self.state = state
        self.index = state / "active.json"
        self.stack = json.loads(self.index.read_text()) if self.index.exists() else []
        self.baseline = state / "baseline.json"
        self.expected = {}
        for entry in self.stack:
            if not entry.startswith("backup-") or Path(entry).name != entry:
                raise ValueError("Invalid backup identifier")
            self.expected.update(self.record(state / entry))

    def prior(self):
        initial = json.loads(self.baseline.read_text()) if self.baseline.exists() else {}
        return {**initial, **self.expected}

    def remember(self, snapshot):
        # Files already identical before adoption have no rollback entry.
        self.state.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=self.state, mode="w", delete=False) as tmp:
            json.dump({name: value for name, value in snapshot.items() if name not in self.expected}, tmp)
        os.replace(tmp.name, self.baseline)

    def record(self, folder):
        installed = json.loads((folder / "installed.json").read_text())
        originals = json.loads((folder / "original.json").read_text())
        names = json.loads((folder / "files.json").read_text())
        if installed.keys() != originals.keys() or set(names) != installed.keys():
            raise ValueError("Inconsistent backup")
        for name, expected in originals.items():
            if Path(name).is_absolute() or ".." in Path(name).parts or not name:
                raise ValueError("Invalid managed path")
            if checksum(folder / name) != expected:
                raise RuntimeError(f"Backup damaged: {name}")
        return installed

    def save(self, entries):
        with tempfile.NamedTemporaryFile(dir=self.state, mode="w", delete=False) as tmp:
            json.dump(entries, tmp)
        os.replace(tmp.name, self.index)

    def push(self, backup):
        self.record(backup)
        self.save(self.stack + [backup.name])

    def restore(self, folder, restore_files, reload_desktop):
        if self.stack and folder.name != self.stack[-1]:
            raise RuntimeError("Restore the newest managed backup first.")
        restore_files(folder)
        if self.stack:
            self.save(self.stack[:-1])
        reload_desktop()

    def uninstall(self, apply_file, reload_desktop):
        if not self.stack:
            self.baseline.unlink(missing_ok=True)
            print("No managed installation. Legacy settings left untouched.")
            return
        targets = {}
        for entry in self.stack:
            folder = self.state / entry
            for name in self.record(folder):
                targets.setdefault(name, folder / name)
        for name, expected in self.expected.items():
            if checksum(self.home / name) != expected:
                raise RuntimeError(f"Local edit detected. Review before uninstalling: {name}")
        recovery = Path(tempfile.mkdtemp(prefix="pre-uninstall-", dir=self.state))
        print("Recovery", recovery, flush=True)
        for name in targets:
            (recovery / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(self.home / name, recovery / name)
        try:
            for name, original in targets.items():
                if original.exists():
                    apply_file(original, self.home / name)
                else:
                    (self.home / name).unlink()
            reload_desktop()
            self.baseline.unlink(missing_ok=True)
            self.save([])
        except BaseException:
            for name in targets:
                apply_file(recovery / name, self.home / name)
            reload_desktop()
            raise
        print("Restored the pre-install desktop files.")
