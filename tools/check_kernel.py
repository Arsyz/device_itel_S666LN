#!/usr/bin/env python3
"""Check the RS4 Kleaf declarations and optionally the resulting flat dist."""
import argparse
import ast
import os
from pathlib import Path
import re
import struct
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("common", type=Path, nargs="?",
                    default=Path("kernel/platform/kernel-6.12/common"))
parser.add_argument("--dist", type=Path)
args = parser.parse_args()
board = args.common / "S666LN"
modules = board / "modules"
errors = []


def require(condition, message):
    if not condition:
        errors.append(message)


# Git for Windows may check out symlinks as plain files. Check the index there;
# on the Linux builder also verify that the links resolve on disk.
if (args.common / ".git").exists():
    index = subprocess.check_output(
        ["git", "-C", str(args.common), "ls-files", "-s", "-z", "S666LN/modules"]
    ).decode().split("\0")
    links = [line.split("\t", 1)[1] for line in index if line.startswith("120000 ")]
    require("S666LN/modules/mtk_panel_ext/mtk_panel_ext.h" in links,
            "Missing Git symlink modes; apply the RS4 symlink repair")
    if os.name == "posix":
        for link in links:
            path = args.common / link
            require(path.is_symlink() and path.is_file(), f"Broken link: {link}")
    print(f"Git symlinks: {len(links)}")


# Read literal attributes only. Never execute Starlark from a checkout.
rules = {}
for stmt in ast.parse((modules / "BUILD.bazel").read_text()).body:
    if not isinstance(stmt, ast.Expr) or not isinstance(stmt.value, ast.Call):
        continue
    rule = stmt.value
    if getattr(rule.func, "id", "") not in ("ddk_module", "kernel_module_group"):
        continue
    attrs = {kw.arg: kw.value for kw in rule.keywords}
    rules[ast.literal_eval(attrs["name"])] = attrs

build = (board / "BUILD.bazel").read_text()
outputs = set(re.findall(r'[/"]([\w.-]+\.ko)"', build))
for label in ast.literal_eval(rules["S666LN_modules"]["srcs"]):
    name = label.removeprefix(":")
    if name not in rules:
        errors.append(f"Unknown module label {label}")
        continue
    attrs = rules[name]
    outputs.add(ast.literal_eval(attrs["out"]))
    for src in ast.walk(attrs["srcs"]):
        if isinstance(src, ast.Constant) and isinstance(src.value, str):
            if src.value.endswith((".c", ".S")) and "*" not in src.value:
                require((modules / src.value).is_file(), f"Missing source: {src.value}")

required = set()
for filename in ("vendor_boot.modules.load", "vendor_boot.modules.load.recovery",
                 "vendor_dlkm.modules.load"):
    items = (board / filename).read_text().split()
    require(items and len(items) == len(set(items)), f"Empty or duplicate entries: {filename}")
    require(not any("x6837" in item.lower() for item in items), f"Donor entry: {filename}")
    if filename.startswith("vendor_boot"):
        for dep in ("mtk_panel_ext.ko", "tran_drm_panel_i2c.ko", "tran_touch.ko"):
            require("panel_s666ln.ko" in items and dep in items and
                    items.index(dep) < items.index("panel_s666ln.ko"), f"{filename}: check {dep}")
        require("log_store.ko" not in items, f"{filename}: premature log_store")
        if filename.endswith(".recovery"):
            require("tkcore.ko" in items and "spi_mt65xx.ko" in items and
                    items.index("tkcore.ko") < items.index("spi_mt65xx.ko"),
                    f"{filename}: check tkcore before SPI")
            for touch in ("td4160.ko", "focaltech_noflash_common.ko"):
                require(touch in items and "spi_mt65xx.ko" in items and "tran_touch.ko" in items and
                        items.index("spi_mt65xx.ko") < items.index(touch) and
                        items.index("tran_touch.ko") < items.index(touch),
                        f"{filename}: check SPI and tran_touch before {touch}")
        for pump in ("hl7138.ko", "sc8548.ko"):
            order = ("charger_class.ko", pump, "mtk_tran_tc30.ko")
            require(all(x in items for x in order) and
                    items.index(order[0]) < items.index(pump) < items.index(order[2]),
                    f"{filename}: check {pump} load order")
    else:
        for touch in ("td4160.ko", "focaltech_noflash_common.ko"):
            require(touch in items, f"{filename}: missing {touch}")
    required.update(items)
    print(f"{filename}: {len(items)}")

for missing in sorted(required - outputs):
    errors.append(f"No Kleaf output for {missing}")
image = (board / "dtbo.img").read_bytes()
require(struct.unpack_from(">I", image)[0] == 0xd7b7ab1e and len(image) <= 8388608,
        "Invalid DTBO header or partition size")
panel = (modules / "panel_s666ln/panel_s666ln.c").read_text()
for compat in ("ft8057s,hdp,dsi,vdo,dpt,ctc,120hz,s666ln",
               "td4160,hdp,dsi,vdo,lce,hkc,120hz,s666ln"):
    require(compat.encode() + b"\0" in image and compat in panel,
            f"DTBO/driver mismatch: {compat}")
if args.dist:
    for name in sorted(required | {"Image.gz", "S666LN.dtb", "dtbo.img", "System.map"}):
        path = args.dist / name
        require(path.is_file() and path.stat().st_size, f"Missing/empty dist file: {name}")
    if (args.dist / "dtbo.img").is_file():
        require((args.dist / "dtbo.img").read_bytes() == image, "Wrong DTBO in dist")
if errors:
    raise SystemExit("\n".join(errors))
print(f"OK: {len(required)} distinct module names")
