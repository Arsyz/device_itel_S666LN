#!/bin/bash

# vendorsetup.sh — itel RS4 (S666LN), LineageOS 24.0 beta branch.
# Sama seperti sebelumnya, hanya target clone yang disesuaikan untuk branch
# lineage-24.0-beta (kernel prebuilt 6.12 + vendor tree milik sendiri).
# Aman dijalankan dua kali: clone dilewati bila direktori sudah ada
# (misalnya karena repo sync dari local_manifest.xml sudah mengambilnya).

clone_if_missing() {
  local branch="$1" url="$2" path="$3"
  if [ -d "$path/.git" ]; then
    echo "- skip $path (already present)"
    return 0
  fi
  git clone -b "$branch" "$url" "$path"
}

#Clone Device Kernel Tree (6.12 prebuilt, branch beta)
clone_if_missing lineage-24.0-beta \
  https://github.com/TatankSutarman/device_itel_S666LN-kernel \
  device/itel/S666LN-kernel

#Clone Common Kernel Tree
clone_if_missing seventeen \
  https://github.com/MillenniumOSS/android_device_millennium_common-kernel \
  device/millennium/common-kernel

#Clone Vendor Tree (branch beta)
clone_if_missing lineage-24.0-beta \
  https://github.com/TatankSutarman/vendor_itel_S666LN \
  vendor/itel/S666LN

#Clone Hardware Mediatek Tree
clone_if_missing seventeen \
  https://github.com/MillenniumOSS/android_hardware_mediatek \
  hardware/mediatek

#Clone Hardware Millenium Tree
clone_if_missing seventeen \
  https://github.com/MillenniumOSS/android_hardware_millennium \
  hardware/millennium

#Clone Millenium IMS Tree
clone_if_missing seventeen \
  https://github.com/MillenniumOSS/android_vendor_mediatek_ims \
  vendor/mediatek/ims

#Clone Millenium Mediatek Sepol
clone_if_missing seventeen \
  https://github.com/MillenniumOSS/android_device_mediatek_sepolicy_vndr \
  device/mediatek/sepolicy_vndr

#Clone Dolby Atmos (LunarisDolby)
clone_if_missing 16 \
  https://github.com/Ghosuto/hardware_dolby \
  hardware/dolby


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
