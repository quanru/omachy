"""Private, opt-in WeType migration and Fcitx Pinyin settings."""
import argparse
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HOME = Path.home()
CONFIG = HOME / ".config/fcitx5/conf/pinyin.conf"
DATA = HOME / ".local/share/fcitx5/pinyin"
FILES = {p.name: p for p in (CONFIG, DATA / "user.dict", DATA / "user.history", DATA / "customphrase")}
STATE = HOME / ".local/state/omarchy-setup/pinyin"
SERVICE = "omarchy-fcitx5.service"


def paging(text):
    # Preserve comments, other Pinyin options and existing bindings.
    lines = text.splitlines()
    for section, key, defaults in (
        ("PrevPage", "comma", ["minus", "Up", "KP_Up", "Page_Up"]),
        ("NextPage", "period", ["equal", "Down", "KP_Down", "Next"]),
    ):
        header = f"[{section}]"
        if header not in lines:
            lines.extend(["", header, *(f"{i}={v}" for i, v in enumerate(defaults))])
        start = lines.index(header) + 1
        end = next((i for i in range(start, len(lines)) if lines[i].startswith("[")), len(lines))
        entries = [(int(m[1]), m[2]) for line in lines[start:end]
                   if (m := re.fullmatch(r"(\d+)\s*=\s*(\S+)", line))]
        if not any(v == key for _, v in entries):
            index = max((i for i, v in entries), default=-1) + 1
            lines.insert(start, f"{index}={key}")
    # Reserve v for English words. Semicolon still opens Quick Phrase.
    for i, line in enumerate(lines):
        if line.startswith("VAsQuickphrase="):
            lines[i] = "VAsQuickphrase=False"
            break
    else:
        lines.insert(0, "VAsQuickphrase=False")
    return ("\n".join(lines) + "\n").encode()


def run(*cmd, **kwargs):
    return subprocess.run(cmd, check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, **kwargs).stdout


def dump(path):
    return run("libime_pinyindict", "-d", path, "/dev/stdout").decode().splitlines()


def merge(current, payload):
    if payload.get("version") != 1 or not payload.get("zh"):
        raise ValueError("Expected a WeType v5 export")
    existing = {}
    if "user.dict" in current:
        for line in dump(FILES["user.dict"]):
            word, code, score = line.split()
            existing[word, code] = score
    system = set()
    syllables = set()
    for row in dump("/usr/share/libime/sc.dict"):
        word, code, _ = row.split()
        system.add((word, code))
        syllables.update(code.split("'"))
    for word, code in payload["zh"]:
        if not re.fullmatch(r"[\u4e00-\u9fff]{2,6}", word):
            raise ValueError("Invalid Chinese entry")
        parts = code.split("'")
        if (word, code) not in system and len(parts) == len(word) and syllables.issuperset(parts):
            existing.setdefault((word, code), "0")
    if not existing:
        raise ValueError("No usable Pinyin entries")
    with tempfile.TemporaryDirectory() as tmp:
        src, out = Path(tmp) / "words", Path(tmp) / "dict"
        src.write_text("".join(f"{w} {code} {v}\n" for (w, code), v in existing.items()))
        run("libime_pinyindict", src, out)
        if {tuple(l.split()[:2]) for l in dump(out)} != existing.keys():
            raise ValueError("Dictionary round trip failed")
        current["user.dict"] = out.read_bytes()
    # Preserve explicit local pins (including initials and email), disabled entries
    # and multiline phrases by appending only missing rules.
    original = current.get("customphrase", b"").decode()
    seen = set()
    for line in original.splitlines():
        if m := re.fullmatch(r"([a-zA-Z]+),-?\d+=(.*)", line):
            seen.add(m.groups())
    new = []

    def add(code, word):
        if (code, word) not in seen and re.fullmatch("[a-z]+", code):
            new.append(f"{code},1={word}\n")
            seen.add((code, word))

    for word, code in existing:
        add(code.replace("'", "").lower(), word)
    for word in payload["en"]:
        # Older exports included undifferentiated single tokens. Never re-pin them.
        if re.fullmatch(r"[a-z]{4,20}", word):
            continue
        if not re.fullmatch(r"[a-z]{2,12}( [a-z]{2,12}){1,3}", word):
            raise ValueError("Invalid English entry")
        add(word.replace(" ", ""), word)
    if new:
        current["customphrase"] = (original + ("" if not original or original.endswith("\n") else "\n") + "".join(new)).encode()
    print(f"Chinese dictionary entries {len(existing)}, added priority rules {len(new)}")


def legacy_entries(original, current):
    """Only exact raw lowercase pins present in a legacy rank-four export."""
    source = set(re.findall(rb"^([a-z]+),4=\1\r?$", original, re.M))
    return source.intersection(re.findall(rb"^([a-z]+),1=\1\r?$", current, re.M))


def clean_legacy(original, current, selected):
    if not selected <= legacy_entries(original, current):
        raise ValueError("Unknown or stale review")
    lines = current.splitlines(keepends=True)
    result = []
    for line in lines:
        m = re.fullmatch(rb"([a-z]+),1=\1", line.rstrip(b"\r\n"))
        if not m or m[1] not in selected:
            result.append(line)
    return b"".join(result)


def read_live():
    if any(p.is_symlink() for p in FILES.values()):
        raise ValueError("Refusing symlinked Fcitx files")
    return {n: p.read_bytes() for n, p in FILES.items() if p.exists()}


def hashes(data):
    return {n: hashlib.sha256(data[n]).hexdigest() if n in data else None for n in FILES}


def backup(data):
    STATE.mkdir(parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(dir=STATE, prefix="backup-"))
    for n, value in data.items():
        (folder / n).write_bytes(value)
    (folder / "manifest.json").write_text(json.dumps(hashes(data)))
    print("Private backup", folder, flush=True)


def restored(folder):
    manifest = json.loads((folder / "manifest.json").read_bytes())
    if not isinstance(manifest, dict) or manifest.keys() != FILES.keys():
        raise ValueError("Unexpected backup contents")
    result = {n: (folder / n).read_bytes() for n in manifest if manifest[n] is not None}
    if hashes(result) != manifest:
        raise ValueError("Damaged backup")
    return result


def write(data, names):
    for n in names:
        path = FILES[n]
        if n not in data:
            path.unlink(missing_ok=True)
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
            pending = Path(tmp) / n
            pending.write_bytes(data[n])
            pending.replace(path)


@contextmanager
def paused():
    run("systemctl", "--user", "stop", SERVICE)
    try:
        yield
    finally:
        run("systemctl", "--user", "start", SERVICE)


def main():
    os.umask(0o077)
    cli = argparse.ArgumentParser(prog="./setup --pinyin", description=__doc__)
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--from-mac", metavar="SSH_HOST")
    mode.add_argument("--legacy", type=Path, help="Original WeType customphrase export")
    cli.add_argument("--review-file", type=Path, help="Create a private list or apply the edited subset")
    mode.add_argument("--backup", action="store_true", help="Snapshot saved files in private state")
    mode.add_argument("--restore", type=Path, help="Replace all four files from a trusted snapshot")
    cli.add_argument("--apply", action="store_true", help="Apply changes after making a private backup")
    args = cli.parse_args()
    if bool(args.legacy) != bool(args.review_file):
        cli.error("Use --legacy and --review-file together")
    if args.legacy:
        original = args.legacy.read_bytes()
        if not args.apply:
            candidates = legacy_entries(original, read_live().get("customphrase", b""))
            with args.review_file.open("xb") as output:
                for code in sorted(candidates):
                    output.write(b"# " + code + b"\n")
            print("Review candidates", len(candidates), "Uncomment only unwanted entries in the private file.")
            return
        if not args.review_file.is_file() or args.review_file.is_symlink():
            cli.error("Expected a regular review file")
        selected = {line for line in args.review_file.read_bytes().splitlines()
                    if line and not line.startswith(b"#")}
    if args.backup:
        if args.apply:
            cli.error("Use --backup alone")
        local = read_live()
        if not local:
            cli.error("No saved Pinyin state to back up")
        backup(local)
        return
    payload = None
    if args.from_mac is not None:
        if not re.fullmatch("[a-zA-Z0-9][a-zA-Z0-9@._-]*", args.from_mac):
            cli.error("Expected an SSH host alias")
        source = Path(__file__).with_name("wetype.py").read_bytes()
        payload = json.loads(run("ssh", "-oBatchMode=yes", args.from_mac,
                                 "python3 -", input=source))

    def plan(before):
        if args.restore:
            return restored(args.restore)
        result = before.copy()
        if args.legacy:
            if selected:
                result["customphrase"] = clean_legacy(original, before.get("customphrase", b""), selected)
            return result
        result[CONFIG.name] = paging(before.get(CONFIG.name, b"").decode())
        if payload is not None:
            merge(result, payload)
        return result
    before = read_live()
    after = plan(before)
    changed = [n for n in FILES if before.get(n) != after.get(n)]
    print("Pending files", ", ".join(changed) or "none")
    if not args.apply or not changed:
        return
    run("systemctl", "--user", "is-active", SERVICE)
    with paused():
        # Shutdown flushes learned words. Rebuild from that version.
        live = read_live()
        if live != before:
            after = plan(live)
        names = [n for n in FILES if live.get(n) != after.get(n)]
        backup(live)
        try:
            write(after, names)
            if read_live() != after:
                raise ValueError("Verification failed")
        except BaseException:
            write(live, names)
            raise
    run("systemctl", "--user", "is-active", SERVICE)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as exc:
        sys.exit(f"{exc.cmd[0]} failed ({exc.returncode}). Check dependencies and the Fcitx service.")
    except (OSError, ValueError, KeyError, TypeError):
        sys.exit("Invalid or unavailable settings, export or backup. Check paths and file formats.")
