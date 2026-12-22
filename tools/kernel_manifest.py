#!/usr/bin/env python3
"""Generate a repo local manifest using the ROM's own Kleaf tool revisions."""
import argparse
from pathlib import Path
import xml.etree.ElementTree as ET

base = "kernel/platform/kernel-6.12"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--snippet", type=Path,
                    default=Path(".repo/manifests/snippets/kernel-6.12.xml"))
parser.add_argument("--existing-platform", action="store_true",
                    help="The parent manifest already includes the 6.12 workspace")
args = parser.parse_args()
if args.existing_platform:
    manifest = ET.Element("manifest")
    ET.SubElement(manifest, "remove-project", path=f"{base}/common")
else:
    manifest = ET.parse(args.snippet).getroot()
    common = manifest.findall(f"project[@path='{base}/common']")
    if len(common) != 1 or manifest.find(f"project[@path='{base}/build/kernel']") is None:
        parser.error("Expected a LineageOS 6.12 platform manifest")
    manifest.remove(common[0])
ET.SubElement(manifest, "remote", name="rs4-kernel", fetch="https://github.com/")
ET.SubElement(manifest, "project", path=f"{base}/common",
              name="Arsyz/android_kernel_itel_S666LN-6.12", remote="rs4-kernel",
              revision="android16-6.12-common", groups="kernel-platform,kernel-platform-612")
ET.indent(manifest)
print(ET.tostring(manifest, encoding="unicode"))
