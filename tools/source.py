"""Export reviewed Git sources only. Never walk the local build directories."""
from pathlib import Path
import subprocess
import zipfile


def git(*args):
    return subprocess.check_output(["git", *args])


def main():
    rev = git("rev-parse", "HEAD").decode().strip()
    approved = set(git("show", rev + ":tools/source-files.txt").decode().splitlines())
    entries = {}
    for entry in git("ls-tree", "-r", "-z", rev).split(b"\0"):
        if not entry:
            continue
        meta, name = entry.decode().split("\t", 1)
        mode, kind, oid = meta.split()
        if mode not in ("100644", "100755") or kind != "blob":
            raise SystemExit("Unexpected link or submodule: " + name)
        entries[name] = oid
    if approved != set(entries):
        raise SystemExit("Review source list changes: " + repr(sorted(approved ^ set(entries))))
    archive = Path("release") / ("GloveLink-source-" + rev[:10] + ".zip")
    archive.parent.mkdir(exist_ok=True)
    tmp = archive.with_suffix(".tmp")
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as out:
        for name, oid in entries.items():
            data = git("cat-file", "blob", oid)
            if name not in ("ipad/Icon152.png", "ipad/Icon167.png"):
                data.decode("utf-8")
                if b"\0" in data or b"BEGIN " + b"PRIVATE KEY" in data or data.startswith(b"version https://git-lfs"):
                    raise SystemExit("Unexpected file content: " + name)
            out.writestr("GloveLink/" + name, data)
    tmp.replace(archive)
    print(archive)


if __name__ == "__main__":
    main()
