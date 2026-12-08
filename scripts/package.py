"""Build a reproducible installable ZIP from the addon's TOC and data notice."""
from pathlib import Path
from tempfile import NamedTemporaryFile
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "DropSense"


def package():
    toc = ADDON / "DropSense.toc"
    lines = toc.read_text(encoding="utf-8").splitlines()
    version = next(line.split()[-1] for line in lines if line.startswith("## Version:"))
    names = [toc.name, "Data/NOTICE.txt"]
    names.extend(line.replace("\\", "/") for line in lines if line and not line.startswith("#"))
    target = ROOT / "dist" / f"DropSense-{version}.zip"
    target.parent.mkdir(exist_ok=True)
    with NamedTemporaryFile(dir=target.parent, delete=False) as tmp:
        path = Path(tmp.name)
    try:
        with ZipFile(path, "w") as archive:
            for name in names:
                entry = ZipInfo(f"DropSense/{name}")
                entry.external_attr = 0o100644 << 16
                archive.writestr(entry, (ADDON / name).read_bytes(), compress_type=ZIP_DEFLATED)
        with ZipFile(path) as archive:
            if archive.testzip() is not None:
                raise ValueError("ZIP integrity check failed")
        path.replace(target)
    finally:
        path.unlink(missing_ok=True)
    return target


if __name__ == "__main__":
    result = package()
    print(f"{result.name}: {result.stat().st_size} bytes")
