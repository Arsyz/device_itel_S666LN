#!/usr/bin/env bash
#
# Apply the fenrir bootloader patches by hand.
#
# Usage: ./device/itel/S666LN/apply_fenrir_patches.sh
#
# This script is NOT called by vendorsetup.sh anymore. vendorsetup.sh runs the
# upstream commands exactly as the original branch does. Run this only when
# you want to verify or re-apply the patches after a "repo sync".
#
# Android 17 moved fs_mgr out of system/core into its own project, so patch
# 0001 lives under system/fs/fs_mgr. The seventeen-yaap branch of
# MillenniumOSS/patches already points at the new path.
#
set -u

TOP="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
BASE="https://raw.githubusercontent.com/MillenniumOSS/patches/seventeen-yaap"

# ---------------------------------------------------------------------------
# Patch 0001: libfs_avb - IsDeviceUnlocked() also accepts verifiedbootstate
# "green", because fenrir reports green while AOSP only accepts "orange".
# ---------------------------------------------------------------------------
echo "== 0001 libfs_avb: IsDeviceUnlocked() accepts \"green\""
_fs_mgr="${TOP}/system/fs/fs_mgr"
if [ ! -d "${_fs_mgr}" ]; then
    echo "   WARNING: ${_fs_mgr} not found"
elif [ -f "${_fs_mgr}/libfs_avb/util.cpp" ] && \
     grep -q 'verified_boot_state == "green"' "${_fs_mgr}/libfs_avb/util.cpp"; then
    echo "   OK: already applied"
elif [ -f "${_fs_mgr}/libfs_avb/util.cpp" ] && \
     grep -q 'return verified_boot_state == "orange";' "${_fs_mgr}/libfs_avb/util.cpp"; then
    sed -i 's/^\([[:space:]]*\)return verified_boot_state == "orange";\r\?$/\1return (verified_boot_state == "orange" || verified_boot_state == "green");/' \
        "${_fs_mgr}/libfs_avb/util.cpp"
    echo "   OK: applied (IsDeviceUnlocked accepts green)"
else
    _p="/tmp/0001-libfs_avb.patch"
    if curl -fsSL "${BASE}/system/fs/fs_mgr/0001-libfs_avb-Allow-LKs-patched-with-fenrir-to-boot-on-A.patch" -o "${_p}" 2>/dev/null && \
       ( cd "${_fs_mgr}" && git apply --check "${_p}" 2>/dev/null ); then
        ( cd "${_fs_mgr}" && git apply "${_p}" )
        echo "   OK: applied (git apply)"
    else
        echo "   WARNING: unknown IsDeviceUnlocked pattern, patch 0001 skipped"
        echo "            check it manually: grep -n IsDeviceUnlocked ${_fs_mgr#"${TOP}/"}/libfs_avb/util.cpp"
    fi
fi

# ---------------------------------------------------------------------------
# Patch 0002: fastbootd always reports the device as unlocked.
#
# system/core on danYAAP already contains the fenrir branch in
# GetDeviceLockStatus(), so this patch normally reports "already applied".
# The soong flag "fastbootd:bypass_lock_state" is still set by device.mk.
# ---------------------------------------------------------------------------
echo "== 0002 fastbootd: GetDeviceLockStatus() always returns false"
_util="${TOP}/system/core/fastboot/device/utility.cpp"
if [ ! -f "${_util}" ]; then
    echo "   WARNING: ${_util} not found"
elif grep -q 'FASTBOOT_BYPASS_LOCK_STATE' "${_util}"; then
    echo "   OK: already applied"
elif grep -q 'GetKernelCmdline("fenrir"' "${_util}"; then
    echo "   OK: already applied (source tree handles fenrir itself)"
else
    _p="/tmp/0002-fastbootd.patch"
    if curl -fsSL "${BASE}/system/core/0002-fastbootd-Always-return-false-for-GetDeviceLockStatu.patch" -o "${_p}" 2>/dev/null && \
       ( cd "${TOP}/system/core" && git apply --check "${_p}" 2>/dev/null ); then
        ( cd "${TOP}/system/core" && git apply "${_p}" )
        echo "   OK: applied (git apply)"
    else
        echo "   WARNING: unknown GetDeviceLockStatus pattern, patch 0002 skipped"
    fi
fi

# ---------------------------------------------------------------------------
# WPA3 patch (optional).
# ---------------------------------------------------------------------------
_p="do_not_set_NL80211_WPA_VERSION_3.patch"
echo "== wpa_supplicant: ${_p}"
if cd "${TOP}/external/wpa_supplicant_8" 2>/dev/null; then
    if curl -fsSL "https://raw.githubusercontent.com/KimelaZX/patches/sixteen/external/wpa_supplicant_8/${_p}" -o "/tmp/${_p}" 2>/dev/null; then
        if git apply --check "/tmp/${_p}" 2>/dev/null; then
            git apply "/tmp/${_p}" && echo "   OK: applied"
        elif git apply --check --reverse "/tmp/${_p}" 2>/dev/null; then
            echo "   OK: already applied"
        else
            echo "   WARNING: does not apply cleanly, skipped (optional)"
        fi
    fi
fi
