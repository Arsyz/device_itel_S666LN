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

clone_missing vendor/itel/S666LN Arsyz/vendor_itel_S666LN lineage-23.2-rebase3
clone_missing hardware/mediatek MillenniumOSS/android_hardware_mediatek sixteen-staging2
clone_missing hardware/millennium MillenniumOSS/android_hardware_millennium sixteen-no_vndk
clone_missing vendor/mediatek/ims MillenniumOSS/android_vendor_mediatek_ims sixteen-oem
clone_missing device/mediatek/sepolicy_vndr MillenniumOSS/android_device_mediatek_sepolicy_vndr sixteen-qpr2-rebase
clone_missing hardware/dolby Ghosuto/hardware_dolby 16

if [[ ! -f vendor/itel/S666LN/S666LN-vendor.mk || ! -f vendor/itel/S666LN/BoardConfigVendor.mk ]]; then
  echo "S666LN: incomplete vendor/itel/S666LN; check the lineage-23.2-rebase3 checkout." >&2
  failed=1
fi

# thermal_core only starts on kernel 5.10. The vendor branch is shared with
# the 5.10 tree, so skip its version check here.
patch_thermal_core() {
  local f=vendor/itel/S666LN/proprietary/vendor/bin/thermal_core
  case "$(md5sum < "$f" | cut -d' ' -f1)" in
    ebcc40ca50f803b457569b3f5f74322a) return 0 ;;
    f22c47b44d404f53df10db24b35a5f31) ;;
    *) echo "S666LN: unexpected $f; not patched" >&2; return 1 ;;
  esac
  printf '\023\000\000\024' |
    dd of="$f" bs=1 seek=$((0x9d48)) conv=notrunc status=none || return 1
  [[ "$(md5sum < "$f" | cut -d' ' -f1)" == ebcc40ca50f803b457569b3f5f74322a ]]
}
patch_thermal_core || failed=1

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
# The kernel is prebuilt, so the ROM build never compiles it. A clean clone of
# our repository follows the published branch; anything else is left alone.
setup_kernel() {
  local path=device/itel/S666LN-kernel repo=https://github.com/Arsyz/device_itel_S666LN-kernel-prebuilt
  local branch=lineage-24.0-6.18 version=6.18 ref url
  ref=refs/remotes/origin/$branch
  if [[ ! -e "$path" && ! -L "$path" ]]; then
    git clone --single-branch --depth 1 -b "$branch" "$repo" "$path" || {
      echo "S666LN: cannot clone the $version kernel; log in to GitHub with access to $repo" >&2
      return 1
    }
  elif [[ -e "$path/.git" ]] && url=$(git -C "$path" config remote.origin.url) &&
      [[ "${url%.git}" == *github.com[/:]"${repo#*github.com/}" ]]; then
    if [[ -n "$(git -C "$path" status --porcelain)" ]] ||
        [[ "$(git -C "$path" rev-parse HEAD)" != "$(git -C "$path" rev-parse -q --verify '@{upstream}')" ]]; then
      echo "S666LN: $path has local changes; not updating it" >&2
    elif ! git -C "$path" fetch -q --depth 1 origin "+refs/heads/$branch:$ref"; then
      echo "S666LN: cannot check for a newer kernel; keeping the current one" >&2
    elif [[ "$(git -C "$path" rev-parse HEAD)" != "$(git -C "$path" rev-parse "$ref")" ||
            "$(git -C "$path" symbolic-ref -q --short HEAD)" != "$branch" ]]; then
      echo "S666LN: switching $path to the published $version kernel"
      git -C "$path" remote set-branches --add origin "$branch" &&
        git -C "$path" checkout -q -B "$branch" --track "origin/$branch" || return 1
    fi
  fi
  [[ "$(cat "$path/version" 2>/dev/null)" == "$version" ]] || {
    echo "S666LN: $path is not a staged $version kernel. Move it away and run this again:" >&2
    echo "  mv $path ../S666LN-kernel.old" >&2
    return 1
  }
  echo "S666LN: using prebuilt kernel $version ($(git -C "$path" log -1 --format=%h 2>/dev/null || echo local))"
}
setup_kernel || failed=1

# lineage-23.2-rebase3 relies on these patches. Skip the ones already applied.
apply_patch() {
  local dir=$1 url=$2 tmp rc=0
  tmp=$(mktemp) || return 1
  if ! curl -fsSL "$url" -o "$tmp"; then
    echo "S666LN: could not download $url" >&2
    rc=1
  elif git -C "$dir" apply --reverse --check "$tmp" 2>/dev/null; then
    echo "S666LN: already applied: ${url##*/}"
  elif git -C "$dir" am "$tmp"; then
    echo "S666LN: applied: ${url##*/}"
  else
    git -C "$dir" am --abort >/dev/null 2>&1
    echo "S666LN: ${url##*/} does not apply to $dir; adapt it to this ROM" >&2
    rc=1
  fi
  rm -f "$tmp"
  return "$rc"
}
raw=https://raw.githubusercontent.com
apply_patch external/wpa_supplicant_8 "$raw/KimelaZX/patches/refs/heads/sixteen/external/wpa_supplicant_8/do_not_set_NL80211_WPA_VERSION_3.patch" || failed=1
# Evolution X carries its own version of the libfs_avb change.
grep -q 'verified_boot_state == "green"' system/core/fs_mgr/libfs_avb/util.cpp ||
  apply_patch system/core "$raw/MillenniumOSS/patches/refs/heads/sixteen/system/core/0001-libfs_avb-Allow-LKs-patched-with-fenrir-to-boot-on-A.patch" || failed=1
apply_patch system/core "$raw/MillenniumOSS/patches/refs/heads/sixteen/system/core/0002-fastbootd-Always-return-false-for-GetDeviceLockStatu.patch" || failed=1
exit "$failed"
) || { return 1 2>/dev/null || exit 1; }
