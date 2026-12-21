#!/bin/bash

(
cd "$(dirname "${BASH_SOURCE[0]}")/../../.." || exit 1
echo "S666LN: checking device dependencies"
failed=0
clone_missing() {
  local path=$1 repo=$2 branch=$3
  if [[ -e "$path/.git" ]]; then
    return 0
  fi
  if [[ -L "$path" || ( -e "$path" && ! -d "$path" ) ]] ||
      [[ -d "$path" && -n "$(ls -A "$path")" ]]; then
    echo "S666LN: keeping existing path $path; verify its contents." >&2
    return 0
  fi
  git clone --single-branch -b "$branch" "https://github.com/$repo" "$path" || {
    echo "S666LN: failed to clone $repo ($branch) into $path" >&2
    failed=1
  }
}

clone_missing vendor/itel/S666LN Arsyz/vendor_itel_S666LN lineage-24.0-beta
clone_missing hardware/mediatek MillenniumOSS/android_hardware_mediatek seventeen
clone_missing hardware/millennium MillenniumOSS/android_hardware_millennium seventeen
clone_missing vendor/mediatek/ims MillenniumOSS/android_vendor_mediatek_ims seventeen
clone_missing device/mediatek/sepolicy_vndr MillenniumOSS/android_device_mediatek_sepolicy_vndr seventeen
clone_missing hardware/dolby Ghosuto/hardware_dolby 16

if [[ ! -f vendor/itel/S666LN/S666LN-vendor.mk || ! -f vendor/itel/S666LN/BoardConfigVendor.mk ]]; then
  echo "S666LN: incomplete vendor/itel/S666LN; check the lineage-24.0-beta checkout." >&2
  failed=1
fi

# Kleaf needs repo-managed tools and sources. See README.md for the manifest.
if [[ ! -x kernel/platform/kernel-6.12/tools/bazel ||
      ! -f kernel/platform/kernel-6.12/common/S666LN/modules/panel_s666ln/panel_s666ln.c ]]; then
  echo "S666LN: sync the kernel platform before building (see device/itel/S666LN/README.md)." >&2
fi
exit "$failed"
) || { return 1 2>/dev/null || exit 1; }

# Applying external patches modifies unrelated source repositories.
if [[ ${S666LN_APPLY_PATCHES:-0} != 1 ]]; then
  return 0 2>/dev/null || exit 0
fi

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
