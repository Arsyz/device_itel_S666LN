#!/bin/bash

# Kleaf needs repo-managed tools and sources. See README.md for the manifest.
if [[ ! -x kernel/platform/kernel-6.12/tools/bazel ||
      ! -f kernel/platform/kernel-6.12/common/S666LN/modules/panel_s666ln/panel_s666ln.c ]]; then
  echo "S666LN: sync the matching kernel platform first (see device/itel/S666LN/README.md)." >&2
  return 1 2>/dev/null || exit 1
fi

#Clone Vendor Tree (branch beta)
git clone -b lineage-24.0-beta https://github.com/Arsyz/vendor_itel_S666LN vendor/itel/S666LN

#Clone Hardware Mediatek Tree
git clone -b seventeen https://github.com/MillenniumOSS/android_hardware_mediatek hardware/mediatek

#Clone Hardware Millenium Tree
git clone https://github.com/MillenniumOSS/android_hardware_millennium -b seventeen hardware/millennium

#Clone Millenium IMS Tree
git clone https://github.com/MillenniumOSS/android_vendor_mediatek_ims -b seventeen vendor/mediatek/ims

#Clone Millenium Mediatek Sepol
git clone https://github.com/MillenniumOSS/android_device_mediatek_sepolicy_vndr -b seventeen device/mediatek/sepolicy_vndr

#Clone Dolby Atmos (LunarisDolby)
git clone https://github.com/Ghosuto/hardware_dolby -b 16 hardware/dolby


RET=0
echo "- Applying WPA3 Patch"
cd external/wpa_supplicant_8
curl https://raw.githubusercontent.com/KimelaZX/patches/refs/heads/sixteen/external/wpa_supplicant_8/do_not_set_NL80211_WPA_VERSION_3.patch | git am || {
  RET=$?
  git am --abort >/dev/null 2>&1
}
cd ../../

echo "- Applying fenrir compatiblity patches"
cd system/core
curl https://raw.githubusercontent.com/MillenniumOSS/patches/refs/heads/sixteen/system/core/0001-libfs_avb-Allow-LKs-patched-with-fenrir-to-boot-on-A.patch | git am || {
  RET=1
  git am --abort >/dev/null 2>&1
}
curl https://raw.githubusercontent.com/MillenniumOSS/patches/refs/heads/sixteen/system/core/0002-fastbootd-Always-return-false-for-GetDeviceLockStatu.patch | git am || {
  RET=1
  git am --abort >/dev/null 2>&1
}
cd ../../

if [ $RET -ne 0 ]; then
  echo "ERROR: Patch is not applied! Maybe it's already patched, or you'll have to adapt it to this specific rom source?"
else
  echo "OK: All patched"
fi
