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

# Android 17 QPR2 build fixes for the repositories above. Each one is skipped
# when it is already there, so upstream fixes and repeated runs are fine.
fix_qpr2() {
  local f=hardware/mediatek/frameworks/telephony-common/Android.bp
  # telephony-common no longer exposes its aconfig flag classes.
  grep -q telephony_flags_core_java_lib "$f" ||
    sed -i 's/^\( *\)"telephony-common",$/&\n\1"telephony_flags_core_java_lib",/' "$f"
  grep -q telephony_flags_core_java_lib "$f" || return 1

  f=vendor/mediatek/ims/Android.bp
  # pushBlankBuffersToNativeWindow() moved out of libstagefright.
  grep -q libstagefright_surface_utils "$f" ||
    sed -i '/name: "libsink-mtk"/,/^}/ s/^\( *\)"libstagefright_foundation",$/&\n\1"libstagefright_surface_utils",/' "$f"
  grep -q libstagefright_surface_utils "$f" || return 1

  f=hardware/dolby/LunarisDolby/src/org/lunaris/dolby/ui/screens/ModernEqualizerScreen.kt
  # Material3 1.5: the anchor needs a type and ExposedDropdownMenu an import.
  if grep -q '\.menuAnchor()' "$f"; then
    sed -i 's/\.menuAnchor()/.menuAnchor(ExposedDropdownMenuAnchorType.PrimaryNotEditable)/' "$f"
    grep -q 'material3\.ExposedDropdownMenu$' "$f" ||
      sed -i 's/^import androidx\.compose\.material3\.ExposedDropdownMenuBox$/import androidx.compose.material3.ExposedDropdownMenu\nimport androidx.compose.material3.ExposedDropdownMenuAnchorType\n&/' "$f"
    grep -q 'material3\.ExposedDropdownMenuAnchorType$' "$f" || return 1
  fi
}
fix_qpr2 || {
  echo "S666LN: could not apply the QPR2 build fixes; check the dependencies." >&2
  failed=1
}

if [[ ! -f vendor/itel/S666LN/S666LN-vendor.mk || ! -f vendor/itel/S666LN/BoardConfigVendor.mk ]]; then
  echo "S666LN: incomplete vendor/itel/S666LN; check the lineage-24.0-beta checkout." >&2
  failed=1
fi

# vendor/apn has no IMS APN for Axis, Indosat 510-21 and Tri. Its build merges
# every *.xml in that folder and drops exact duplicates.
add_apns() {
  local src=device/itel/S666LN/configs/apn/S666LN-ID.xml dst=vendor/apn/S666LN-ID.xml
  if ! grep -qs local_apns_conf vendor/apn/Android.bp; then
    echo "S666LN: vendor/apn not found or uses another layout; skipping IMS APNs" >&2
    return 0
  fi
  cmp -s "$src" "$dst" || cp "$src" "$dst"
}
add_apns || {
  echo "S666LN: could not add the IMS APNs" >&2
  failed=1
}
# Never replace an existing kernel tree: it may hold another version or a local build.
setup_kernel() {
  local path=device/itel/S666LN-kernel repo=https://github.com/Arsyz/device_itel_S666LN-kernel
  local branch=lineage-24.0-6.18
  if [[ ! -e "$path" ]]; then
    if git ls-remote --exit-code --heads "$repo" "$branch" >/dev/null 2>&1; then
      git clone --single-branch --depth 1 -b "$branch" "$repo" "$path" || return 1
    else
      echo "S666LN: no published 6.18 kernel yet; stage one with tools/stage_kernel.py" >&2
      return 1
    fi
  fi
  [[ "$(cat "$path/version" 2>/dev/null)" == 6.18 ]] || {
    echo "S666LN: $path does not hold a staged 6.18 kernel; move it away or restage it" >&2
    return 1
  }
}
setup_kernel || failed=1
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
