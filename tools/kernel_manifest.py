#!/usr/bin/env python3
"""Prefer the ROM's Kleaf snippet, with a bundled 6.12 fallback."""
import argparse
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

base = "kernel/platform/kernel-6.12"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--snippet", type=Path)
parser.add_argument("--existing-platform", action="store_true",
                    help="The parent manifest already includes the 6.12 workspace")
args = parser.parse_args()
if args.existing_platform:
    manifest = ET.Element("manifest")
    ET.SubElement(manifest, "remove-project", path=f"{base}/common")
else:
    snippet = args.snippet or Path(".repo/manifests/snippets/kernel-6.12.xml")
    bundled = args.snippet is None and not snippet.exists()
    if bundled:
        snippet = Path(__file__).resolve().parent / "snippets/kernel-6.12.xml"
        print("S666LN: using bundled Kleaf 6.12 manifest", file=sys.stderr)
    try:
        manifest = ET.parse(snippet).getroot()
    except (OSError, ET.ParseError) as exc:
        parser.error(f"Cannot read {snippet}: {exc}")
    common = manifest.findall(f"project[@path='{base}/common']")
    if len(common) != 1 or manifest.find(f"project[@path='{base}/build/kernel']") is None:
        parser.error("Expected a LineageOS 6.12 platform manifest")
    manifest.remove(common[0])
    if bundled:
        # ROM manifests need not declare a remote named "aosp".
        ET.SubElement(manifest, "remote", name="rs4-aosp",
                      fetch="https://android.googlesource.com/")
        for project in manifest.findall("project"):
            project.set("remote", "rs4-aosp")
ET.SubElement(manifest, "remote", name="rs4-kernel", fetch="https://github.com/")
ET.SubElement(manifest, "project", path=f"{base}/common",
              name="Arsyz/android_kernel_itel_S666LN-6.12", remote="rs4-kernel",
              revision="android16-6.12-common", groups="kernel-platform,kernel-platform-612")
ET.indent(manifest)
print(ET.tostring(manifest, encoding="unicode"))
