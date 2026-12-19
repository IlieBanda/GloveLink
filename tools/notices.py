"""Assemble the license bundle from tracked notices, preserving their text."""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
names = [name for name in (root / "tools/source-files.txt").read_text().splitlines()
             if name.startswith("licenses/")]
for name in ["LICENSE", "THIRD_PARTY_NOTICES.md", *names]:
    print(name, "\n", (root / name).read_text(encoding="utf-8"), "\n", sep="")
