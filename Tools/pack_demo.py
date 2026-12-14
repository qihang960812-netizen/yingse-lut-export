#!/usr/bin/env python3
"""Create the exact download served by GitHub Pages from an explicit allowlist."""
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile, ZipInfo

app = Path(__file__).resolve().parents[1]
samples = app / "Samples"
archive = app / "docs" / "media" / "YingSe-SLog3-Kit.zip"
looks = ["01_Neutral", "02_Honey", "03_CoolMist", "04_TealAmber", "05_Rose", "06_Silver"]
files = {"LICENSE": app / "LICENSE", "README.md": samples / "README.md",
         "Studio-SLog3.mp4": samples / "Studio-SLog3.mp4"}
for look in looks:
    key = f"LUTs/{look}.cube"
    files[key] = samples / key

archive.parent.mkdir(parents=True, exist_ok=True)
with ZipFile(archive, "w") as z:
    for key, source in files.items():
        info = ZipInfo(f"YingSe-SLog3/{key}", (2026, 12, 13, 0, 0, 0))
        info.create_system = 3
        info.external_attr = 0o100644 << 16
        method = ZIP_STORED if key.endswith(".mp4") else ZIP_DEFLATED
        z.writestr(info, source.read_bytes(), compress_type=method)
with ZipFile(archive) as z:
    assert len(z.namelist()) == 9 and z.testzip() is None
    for key, source in files.items():
        assert z.read(f"YingSe-SLog3/{key}") == source.read_bytes()
print(archive.name, archive.stat().st_size, "bytes")
