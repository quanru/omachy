"""Run on the Mac. Export only dictionary keys from a temporary WeType v5 snapshot."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


def extract(db):
    def keys(name):
        prefix = ("!" + name + "!").encode()
        for key in db.iterator(prefix=prefix, include_value=False):
            yield key[len(prefix):].decode("utf-8", errors="replace")

    chinese, english = set(), set()
    for key in keys("u_d_v_p"):
        if re.fullmatch(r"[a-z,]+\x01[\u4e00-\u9fff]{2,6}", key):
            syllables, word = key.split("\x01")
            if len(syllables.split(",")) == len(word):
                chinese.add((word, syllables.replace(",", "'")))
    # A single lowercase token can be raw Pinyin committed with Enter.
    # These indexes do not distinguish deliberate words from accidental commits.
    for index in ("en_fe", "env2"):
        for word in keys(index):
            if re.fullmatch(r"[a-z]{2,12}( [a-z]{2,12}){1,3}", word):
                english.add(word)
    if not chinese:
        raise RuntimeError("No recognized WeType v5 Chinese entries")
    return {"version": 1, "zh": sorted(chinese), "en": sorted(english)}


if __name__ == "__main__":
    if sys.stdout.isatty():
        sys.exit("Refusing to print personal words to a terminal")
    root = Path.home() / "Library/Application Support/WeType/userDict/v5"
    dbs = list(root.glob("*/CURRENT"))
    if len(dbs) != 1:
        sys.exit("Expected exactly one WeType v5 dictionary")
    with tempfile.TemporaryDirectory(prefix="wetype-") as tmp:
        try:
            import plyvel
        except ModuleNotFoundError:
            reader = Path(tmp) / "reader"
            subprocess.run([sys.executable, "-m", "pip", "install", "--disable-pip-version-check",
                            "--only-binary=:all:", "--no-deps", "--target", str(reader),
                            "plyvel-ci==1.5.1"], check=True, stdout=subprocess.DEVNULL)
            sys.path.insert(0, str(reader))
            import plyvel
        snapshot = shutil.copytree(dbs[0].parent, Path(tmp) / "snapshot")
        with plyvel.DB(str(snapshot), create_if_missing=False) as db:
            json.dump(extract(db), sys.stdout, ensure_ascii=False)
