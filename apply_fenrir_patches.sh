#!/usr/bin/env bash
#
# Apply the system/core patches required when the itel RS4 runs a
# fenrir-patched LK (custom bootloader).
#
# Usage: ./device/itel/S666LN/apply_fenrir_patches.sh
#
# Why not a plain "git apply":
#   the danYAAP system/core is an Android 17 rebase, while the
#   MillenniumOSS patches were written against AOSP/BLAM, so the hunk
#   offsets do not line up and "git apply" fails on every envsetup.
#   Each patch is therefore matched by pattern instead:
#     - the change is already there -> nothing is done
#     - the pattern is found          -> the line is rewritten in place
#     - the pattern is unknown       -> "git apply --3way", then a warning
#
set -u

TOP="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
PATCH_BRANCH="sixteen"
BASE="https://raw.githubusercontent.com/MillenniumOSS/patches/${PATCH_BRANCH}/system/core"

# ---------------------------------------------------------------------------
# Patch 0001: fs_mgr/libfs_avb/util.cpp - IsDeviceUnlocked() also accepts
# verifiedbootstate "green" (fenrir reports green, AOSP only accepts
# "orange").
#
# The file name differs between trees: some have util.cpp, others have
# fs_avb.cpp. Both are checked.
# ---------------------------------------------------------------------------
echo "== 0001 libfs_avb: IsDeviceUnlocked() accepts \"green\""
curl -fsSL "${BASE}/0001-libfs_avb-Allow-LKs-patched-with-fenrir-to-boot-on-A.patch" \
    -o /tmp/0001-libfs_avb.patch 2>/dev/null

_found=0
for f in "${TOP}/system/core/fs_mgr/libfs_avb/util.cpp" \
         "${TOP}/system/core/fs_mgr/libfs_avb/fs_avb.cpp"; do
    [ -f "${f}" ] || continue
    _found=1
    echo "   checking ${f#"${TOP}/"}"
    if grep -q 'verified_boot_state == "green"' "${f}"; then
        echo "   OK: already applied"
        continue
    fi
    if grep -q 'return verified_boot_state == "orange";' "${f}"; then
        sed -i 's/^\([[:space:]]*\)return verified_boot_state == "orange";\r\?$/\1return (verified_boot_state == "orange" || verified_boot_state == "green");/' "${f}"
        echo "   OK: applied (IsDeviceUnlocked accepts green)"
    elif [ -f /tmp/0001-libfs_avb.patch ] && \
         ( cd "${TOP}/system/core" && git apply --check /tmp/0001-libfs_avb.patch 2>/dev/null ); then
        ( cd "${TOP}/system/core" && git apply /tmp/0001-libfs_avb.patch )
        echo "   OK: applied (git apply)"
    else
        echo "   WARNING: unknown IsDeviceUnlocked pattern, patch 0001 skipped"
        echo "            check it manually: grep -n IsDeviceUnlocked system/core/fs_mgr/libfs_avb/"
    fi
done
[ "${_found}" -eq 0 ] && echo "   WARNING: util.cpp and fs_avb.cpp not found"

# ---------------------------------------------------------------------------
# Patch 0002: fastbootd always reports the device as unlocked.
# It only takes effect when the soong config variable
# "fastbootd:bypass_lock_state" is true (vendorsetup.sh adds it to
# BoardConfig.mk).
# ---------------------------------------------------------------------------
echo "== 0002 fastbootd: GetDeviceLockStatus() always returns false"
curl -fsSL "${BASE}/0002-fastbootd-Always-return-false-for-GetDeviceLockStatu.patch" \
    -o /tmp/0002-fastbootd.patch 2>/dev/null

_util="${TOP}/system/core/fastboot/device/utility.cpp"
if [ -f "${_util}" ]; then
    if grep -q 'FASTBOOT_BYPASS_LOCK_STATE' "${_util}"; then
        echo "   OK: already applied"
    elif grep -q 'return android::base::GetProperty("ro.boot.verifiedbootstate", "") == "green";' "${_util}"; then
        sed -i 's|^\([[:space:]]*\)return android::base::GetProperty("ro.boot.verifiedbootstate", "") == "green";\r\?$|\1#ifdef FASTBOOT_BYPASS_LOCK_STATE\n\1return false;\n\1#else\n\1return android::base::GetProperty("ro.boot.verifiedbootstate", "") == "green";\n\1#endif|' "${_util}"
        echo "   OK: applied (utility.cpp)"
    elif [ -f /tmp/0002-fastbootd.patch ] && \
         ( cd "${TOP}/system/core" && git apply --check /tmp/0002-fastbootd.patch 2>/dev/null ); then
        ( cd "${TOP}/system/core" && git apply /tmp/0002-fastbootd.patch )
        echo "   OK: applied (git apply)"
    else
        echo "   WARNING: unknown GetDeviceLockStatus pattern, patch 0002 skipped"
    fi
else
    echo "   WARNING: ${_util} not found"
fi

# The cppflags select() for the fastbootd module. It is inserted by marker so
# it does not depend on the line numbers of Android.bp.
_bp="${TOP}/system/core/fastboot/Android.bp"
if [ -f "${_bp}" ]; then
    if grep -q 'bypass_lock_state' "${_bp}"; then
        echo "   OK: Android.bp already has the bypass_lock_state cppflags"
    else
        sed -i '0,/^cc_binary {$/s||cc_binary {\n    // fenrir: enable -DFASTBOOT_BYPASS_LOCK_STATE (system/core patch 0002)\n    cppflags: select(soong_config_variable("fastbootd", "bypass_lock_state"), {\n        true: ["-DFASTBOOT_BYPASS_LOCK_STATE"],\n        default: [],\n    }),|' "${_bp}"
        if grep -q 'bypass_lock_state' "${_bp}"; then
            echo "   OK: Android.bp got the bypass_lock_state cppflags"
        else
            echo "   WARNING: no \"cc_binary {\" block found in Android.bp, add it manually (README 7d)"
        fi
    fi
else
    echo "   WARNING: ${_bp} not found"
fi

# ---------------------------------------------------------------------------
# WPA3 patch (optional).
# ---------------------------------------------------------------------------
cd "${TOP}/external/wpa_supplicant_8" 2>/dev/null || exit 0
_p="do_not_set_NL80211_WPA_VERSION_3.patch"
echo "== wpa_supplicant: ${_p}"
if curl -fsSL "https://raw.githubusercontent.com/KimelaZX/patches/sixteen/external/wpa_supplicant_8/${_p}" -o "/tmp/${_p}"; then
    if git apply --check "/tmp/${_p}" 2>/dev/null; then
        git apply "/tmp/${_p}" && echo "   OK: applied"
    elif git apply --check --reverse "/tmp/${_p}" 2>/dev/null; then
        echo "   OK: already applied"
    else
        echo "   WARNING: does not apply cleanly, skipped (optional)"
    fi
fi
