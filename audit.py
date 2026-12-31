"""Read-only source, distribution and live desktop checks. Never run an inspected bundle."""
import base64
import hashlib
import io
from pathlib import Path
import subprocess
import tarfile

from install import ROOT, digest
from pack import HEADER, SOURCES


def inventory():
    return sorted(set(SOURCES))


def check_catalog():
    from modules import CATALOG, DOCUMENT
    from preferences import DEFAULTS, GROUPS, KEYS, OPTIONS, RESERVED
    from sync_config import FILES
    errors = []
    names = set(inventory())
    required = set(FILES)
    for spec in CATALOG.values():
        required.update(spec["files"])
    for folder in ("hypr", "bin", "ui"):
        required.update(str(f.relative_to(ROOT)) for f in (ROOT / folder).iterdir() if f.is_file())
    errors.extend("Not packaged: " + n for n in sorted(required - names))
    for name in sorted(names):
        path = ROOT / name
        if not path.is_file() or path.resolve() != path:
            errors.append("Missing or linked: " + name)
    keys = [k for spec in CATALOG.values() for k in spec["shortcuts"]]
    keys += [k for g in GROUPS.values() for k in g["defaults"]]
    if len(keys) != len(set(keys)) or set(keys) & CATALOG.keys() or len(KEYS) != len(RESERVED):
        errors.append("Duplicate or ambiguous setting IDs")
    for owner, group in GROUPS.items():
        if owner not in CATALOG or any(v not in OPTIONS[owner] for v in group["defaults"].values()):
            errors.append("Invalid choices: " + owner)
    ids = set(CATALOG) | set(DEFAULTS) | {v for options in OPTIONS.values() for v in options}
    for key in sorted(ids):
        row = DOCUMENT["labels"].get(key)
        if not isinstance(row, list) or len(row) != 2 or not all(isinstance(v, str) and v.strip() for v in row):
            errors.append("Missing bilingual label: " + key)
    return errors


def inspect_bundle(path):
    if not path.is_file():
        return ["Missing installer"]
    try:
        with path.open("rb") as stream:
            if stream.read(len(HEADER)) != HEADER:
                return ["Installer header differs"]
            payload = base64.b64decode(b"".join(stream.read().split()), validate=True)
        expected = {n: digest(ROOT / n) for n in inventory()}
        manifest = "".join(f"{v}  {k}\n" for k, v in expected.items()).encode()
        expected["SHA256SUMS"] = hashlib.sha256(manifest).hexdigest()
        changed = []
        with tarfile.open(fileobj=io.BytesIO(payload), mode="r:gz") as archive:
            for member in archive:
                if not member.isfile() or member.name not in expected:
                    return ["Unexpected or duplicate archive entry"]
                with archive.extractfile(member) as file:
                    if hashlib.file_digest(file, "sha256").hexdigest() != expected.pop(member.name):
                        changed.append("Changed: " + member.name)
        return changed + ["Missing: " + n for n in sorted(expected)]
    except (OSError, ValueError, EOFError, tarfile.TarError):
        return ["Unreadable installer"]


def audit(bundle=None):
    from diagnostics import doctor
    live = doctor()
    errors = check_catalog()
    archive = inspect_bundle(bundle or ROOT / "dist/Omarchy-Keys.sh")
    git = None
    if (ROOT / ".git").exists():
        files = inventory() + ["maintain", "tests"]
        if not (ROOT / "maintain").is_file():
            errors.append("Missing maintenance entry point")
        def paths(*args):
            return set(subprocess.check_output(["git", *args, "-z", "--", *files],
                                              cwd=ROOT, text=True).split("\0")) - {""}
        git = dict(untracked=sorted(paths("ls-files", "--others", "--exclude-standard")),
                   modified=sorted(paths("diff", "--name-only", "HEAD")))
    return dict(ok=live["ok"] and not errors and not archive and not (git and any(git.values())),
                catalog=errors, bundle=archive, git=git, desktop=live)
