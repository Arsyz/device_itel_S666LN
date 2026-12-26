#!/usr/bin/env python3
"""Stage a finished RS4 kernel build for the ROM build.

Collects Image.gz, the DTB, the DTBO, the UAPI headers and every module into
one directory, and stops if the set is incomplete. It does not test hardware.
"""
import argparse
import hashlib
from pathlib import Path
import shutil
import struct
import tarfile
import tempfile

LISTS = ("vendor_boot.modules.load", "vendor_boot.modules.load.recovery",
         "vendor_dlkm.modules.load")


def modinfo(path):
    """Return the .modinfo fields of an arm64 module."""
    data = path.read_bytes()
    if data[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", data, 18)[0] != 183:
        raise SystemExit(f"Not an arm64 ELF module: {path}")
    offset, = struct.unpack_from("<Q", data, 40)
    size, count, names = struct.unpack_from("<HHH", data, 58)
    sections = [struct.unpack_from("<IIQQQQ", data, offset + i * size) for i in range(count)]
    strings = sections[names][4]
    for name, _, _, _, start, length in sections:
        if data[strings + name:strings + name + 9] == b".modinfo\0":
            fields = data[start:start + length].decode(errors="replace").split("\0")
            return dict(f.split("=", 1) for f in fields if "=" in f)
    raise SystemExit(f"No .modinfo section: {path}")


def key(name):
    return name.removesuffix(".ko").replace("-", "_")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--modules", type=Path, required=True, nargs="+",
                        help="Directories searched recursively for *.ko")
    parser.add_argument("--image", type=Path, required=True, help="Image.gz")
    parser.add_argument("--dtb", type=Path, required=True)
    parser.add_argument("--dtbo", type=Path, required=True)
    parser.add_argument("--uapi", type=Path, required=True, help="kernel-uapi-headers.tar.gz")
    parser.add_argument("--lists", type=Path, required=True,
                        help="Directory with the three *.modules.load files")
    parser.add_argument("--out", type=Path, required=True, help="New directory to create")
    parser.add_argument("--version", default="6.18")
    args = parser.parse_args()
    if args.out.exists():
        raise SystemExit(f"{args.out} exists; choose a new directory")

    errors, found = [], {}
    for path in sorted(p for d in args.modules for p in d.rglob("*.ko")):
        old = found.setdefault(key(path.name), path)
        if old is not path and (old.name != path.name or
                hashlib.sha256(old.read_bytes()).digest() != hashlib.sha256(path.read_bytes()).digest()):
            errors.append(f"Two different builds of {path.name}: {old} and {path}")
    info = {name: modinfo(path) for name, path in found.items()}
    magic = {i.get("vermagic", "") for i in info.values()}
    if len(magic) != 1:
        errors.append(f"Expected one vermagic, found {len(magic)}: {sorted(magic)}")
    if not all(m.startswith(args.version + ".") for m in magic):
        errors.append(f"Modules are not built for {args.version}: {sorted(magic)}")
    deps = {n: [key(d) for d in i.get("depends", "").split(",") if d] for n, i in info.items()}
    for name, needed in deps.items():
        errors += [f"{name}: missing dependency {d}" for d in needed if d not in found]

    lists = {}
    for filename in LISTS:
        items = (args.lists / filename).read_text().split()
        if not items or len(items) != len(set(map(key, items))):
            errors.append(f"{filename}: empty or duplicate entries")
        errors += [f"{filename}: no module {i}" for i in items if key(i) not in found]
        lists[filename] = [found[key(i)].name for i in items if key(i) in found]

    # First-stage init and recovery can only load what the ramdisk contains.
    ramdisk, queue = set(), [key(i) for f in LISTS[:2] for i in lists[f]]
    while queue:
        name = queue.pop()
        if name in found and name not in ramdisk:
            ramdisk.add(name)
            queue += deps[name]

    for path, value, label in ((args.image, b"\x1f\x8b", "gzip kernel"),
                               (args.dtb, b"\xd0\x0d\xfe\xed", "DTB"),
                               (args.dtbo, b"\xd7\xb7\xab\x1e", "DTBO")):
        with path.open("rb") as file:
            if file.read(len(value)) != value:
                errors.append(f"{path} is not a {label}")
    if errors:
        raise SystemExit("\n".join(errors))

    args.out.parent.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix=args.out.name + ".", dir=args.out.parent))
    try:
        for name in ("modules", "dtb", "kernel-headers"):
            (tmp / name).mkdir()
        for path in found.values():
            shutil.copyfile(path, tmp / "modules" / path.name)
        shutil.copyfile(args.image, tmp / "Image.gz")
        shutil.copyfile(args.dtb, tmp / "dtb/mt6789.dtb")
        shutil.copyfile(args.dtbo, tmp / "dtbo.img")
        lists["vendor_boot.modules"] = sorted(found[n].name for n in ramdisk)
        for filename, items in lists.items():
            (tmp / filename).write_text("\n".join(items) + "\n", newline="\n")
        with tarfile.open(args.uapi) as tar:
            tar.extractall(tmp / "kernel-headers", filter="data")
        if not (tmp / "kernel-headers/usr/include/linux/version.h").is_file():
            raise SystemExit(f"{args.uapi} has no usr/include/linux/version.h")
        major, minor = args.version.split(".")
        (tmp / "kernel-headers/Makefile").write_text(
            f"VERSION = {major}\nPATCHLEVEL = {minor}\nSUBLEVEL = 0\n\n"
            "headers_install:\n\t@mkdir -p $(O)/usr\n\t@rsync -mrq $(CURDIR)/usr/ $(O)/usr/\n\n"
            "all:\n\t@true\n", newline="\n")
        (tmp / "version").write_text(args.version + "\n", newline="\n")
        tmp.chmod(0o755)
        tmp.rename(args.out)
    except BaseException:
        shutil.rmtree(tmp, ignore_errors=True)
        raise
    print(f"OK: {len(found)} modules, {len(ramdisk)} in the ramdisk, {magic.pop()}")


if __name__ == "__main__":
    main()
