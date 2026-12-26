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
# Kleaf uses the ROM's tool revisions and repo-created symlinks.
setup_kernel() {
  local base=kernel/platform/kernel-6.12 dt=device/itel/S666LN
  local xml=.repo/local_manifests/rs4-kernel.xml projects path tmp
  local -a missing=() options=()
  [[ -d .repo ]] || { echo "S666LN: expected a repo checkout" >&2; return 1; }
  projects=$(repo list -a -p) || return 1
  if ! grep -Fxq "$base/common" <<< "$projects" ||
     [[ ! -e "$base/common/.git" && ! -e "$xml" ]]; then
    [[ ! -e "$xml" && ! -L "$xml" ]] || {
      echo "S666LN: check existing $xml and manifest groups" >&2; return 1;
    }
    if grep -Fxq "$base/common" <<< "$projects"; then
      options+=(--existing-platform)
    elif grep -Fq "$base/" <<< "$projects"; then
      echo "S666LN: incomplete kernel manifest; check $base" >&2
      return 1
    fi
    mkdir -p .repo/local_manifests || return 1
    tmp=$(mktemp "$xml.XXXXXXXX") || return 1
    if ! python3 "$dt/tools/kernel_manifest.py" "${options[@]}" > "$tmp" ||
       ! ln "$tmp" "$xml"; then
      rm -f "$tmp"
      return 1
    fi
    rm -f "$tmp"
    projects=$(repo list -a -p) || return 1
  fi
  for path in common build/kernel; do
    grep -Fxq "$base/$path" <<< "$projects" || {
      echo "S666LN: missing manifest project $base/$path" >&2; return 1;
    }
  done
  while IFS= read -r path; do
    [[ "$path" == "$base/"* ]] || continue
    [[ -e "$path/.git" ]] && continue
    if [[ -L "$path" || ( -e "$path" && -n "$(ls -A "$path")" ) ]]; then
      echo "S666LN: refusing to overwrite $path" >&2
      return 1
    fi
    missing+=("$path")
  done <<< "$projects"
  if (( ${#missing[@]} )); then
    # Even a targeted sync can prune projects removed from the manifest.
    if { [[ -d "$dt/.git" && ! -L "$dt/.git" ]] && grep -Fxq "$dt" <<< "$projects"; } ||
       { grep -Fxq "$dt" .repo/project.list 2>/dev/null && ! grep -Fxq "$dt" <<< "$projects"; }; then
      echo "S666LN: conflicting DT registration; skipping sync to protect $dt" >&2
      return 1
    fi
    echo "S666LN: syncing ${#missing[@]} missing kernel projects"
    repo sync -c -j8 --fail-fast --no-manifest-update "${missing[@]}" || return 1
  fi
  [[ -x "$base/tools/bazel" && -s "$base/common/S666LN/vendor_boot.modules.load" &&
     -f "$base/common/S666LN/modules/panel_s666ln/panel_s666ln.c" ]] || {
    echo "S666LN: incomplete Kleaf workspace or wrong RS4 common checkout" >&2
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
