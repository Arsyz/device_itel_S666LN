#!/usr/bin/env bash
#
# Apply the system/core patches required when the itel RS4 runs a
# fenrir-patched LK (custom bootloader).
#
# Usage: ./device/itel/S666LN/apply_fenrir_patches.sh
#
# Kenapa tidak memakai "git apply" biasa:
#   system/core di source danYAAP bukan base yang sama dengan patch
#   MillenniumOSS (danYAAP memakai rebase Android 17), jadi posisi baris
#   hunk sering meleset beberapa baris. Karena itu setiap patch punya
#   pengecekan sendiri:
#     - kalau perubahan sudah ada  -> tidak diulang
#     - kalau pola yang dicari ada -> diubah langsung dengan sed
#     - kalau pola tidak ada       -> baru "git apply --3way", terakhir WARN
#
set -u

TOP="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
PATCH_BRANCH="sixteen"
BASE="https://raw.githubusercontent.com/MillenniumOSS/patches/${PATCH_BRANCH}/system/core"

# ---------------------------------------------------------------------------
# Patch 0001: fs_mgr/libfs_avb/util.cpp - IsDeviceUnlocked() juga menerima
# verifiedbootstate "green" (fenrir melaporkan green, AOSP hanya "orange").
#
# Versi file berbeda antar tree: ada yang di util.cpp, ada yang di
# fs_avb.cpp. Keduanya dicari.
# ---------------------------------------------------------------------------
echo "== 0001 libfs_avb: IsDeviceUnlocked() terima \"green\""
_p1="${BASE}/0001-libfs_avb-Allow-LKs-patched-with-fenrir-to-boot-on-A.patch"
curl -fsSL "${_p1}" -o /tmp/0001-libfs_avb.patch 2>/dev/null

_found=0
for f in "${TOP}/system/core/fs_mgr/libfs_avb/util.cpp" \
         "${TOP}/system/core/fs_mgr/libfs_avb/fs_avb.cpp"; do
    [ -f "${f}" ] || continue
    _found=1
    echo "   cek ${f#"${TOP}/"}"
    if grep -q 'verified_boot_state == "green"' "${f}"; then
        echo "   OK: sudah ter-apply"
        continue
    fi
    if grep -q 'return verified_boot_state == "orange";' "${f}"; then
        sed -i 's/^\([[:space:]]*\)return verified_boot_state == "orange";\r\?$/\1return (verified_boot_state == "orange" || verified_boot_state == "green");/' "${f}"
        echo "   OK: applied (IsDeviceUnlocked menerima green)"
    elif [ -f /tmp/0001-libfs_avb.patch ] && \
         ( cd "${TOP}/system/core" && git apply --check /tmp/0001-libfs_avb.patch 2>/dev/null ); then
        ( cd "${TOP}/system/core" && git apply /tmp/0001-libfs_avb.patch )
        echo "   OK: applied (git apply)"
    else
        echo "   WARN: pattern IsDeviceUnlocked tidak dikenal, patch 0001 dilewati"
    fi
done
[ "${_found}" -eq 0 ] && echo "   WARN: util.cpp/fs_avb.cpp tidak ditemukan"

# ---------------------------------------------------------------------------
# Patch 0002: fastbootd selalu melaporkan unlocked.
# Aktif hanya kalau soong config "fastbootd:bypass_lock_state" = true
# (ditambahkan otomatis ke BoardConfig.mk oleh vendorsetup.sh).
# ---------------------------------------------------------------------------
echo "== 0002 fastbootd: GetDeviceLockStatus() selalu false"
curl -fsSL "${BASE}/0002-fastbootd-Always-return-false-for-GetDeviceLockStatu.patch" \
    -o /tmp/0002-fastbootd.patch 2>/dev/null

_util="${TOP}/system/core/fastboot/device/utility.cpp"
if [ -f "${_util}" ]; then
    if grep -q 'FASTBOOT_BYPASS_LOCK_STATE' "${_util}"; then
        echo "   OK: sudah ter-apply"
    elif grep -q 'return android::base::GetProperty("ro.boot.verifiedbootstate", "") == "green";' "${_util}"; then
        sed -i 's|^\([[:space:]]*\)return android::base::GetProperty("ro.boot.verifiedbootstate", "") == "green";\r\?$|\1#ifdef FASTBOOT_BYPASS_LOCK_STATE\n\1return false;\n\1#else\n\1return android::base::GetProperty("ro.boot.verifiedbootstate", "") == "green";\n\1#endif|' "${_util}"
        echo "   OK: applied (utility.cpp)"
    elif [ -f /tmp/0002-fastbootd.patch ] && \
         ( cd "${TOP}/system/core" && git apply --check /tmp/0002-fastbootd.patch 2>/dev/null ); then
        ( cd "${TOP}/system/core" && git apply /tmp/0002-fastbootd.patch )
        echo "   OK: applied (git apply)"
    else
        echo "   WARN: GetDeviceLockStatus tidak dikenal, patch 0002 dilewati"
    fi
else
    echo "   WARN: ${_util} tidak ditemukan"
fi

# cppflags select() untuk modul cc_binary fastbootd. Ditambahkan dengan
# penanda, supaya aman walau posisi baris di Android.bp berbeda.
_bp="${TOP}/system/core/fastboot/Android.bp"
if [ -f "${_bp}" ]; then
    if grep -q 'bypass_lock_state' "${_bp}"; then
        echo "   OK: Android.bp sudah punya cppflags bypass_lock_state"
    else
        sed -i '0,/^cc_binary {$/s||cc_binary {\n    // fenrir: aktifkan -DFASTBOOT_BYPASS_LOCK_STATE (patch system/core 0002)\n    cppflags: select(soong_config_variable("fastbootd", "bypass_lock_state"), {\n        true: ["-DFASTBOOT_BYPASS_LOCK_STATE"],\n        default: [],\n    }),|' "${_bp}"
        if grep -q 'bypass_lock_state' "${_bp}"; then
            echo "   OK: Android.bp diberi cppflags bypass_lock_state"
        else
            echo "   WARN: Android.bp tidak punya blok \"cc_binary {\" - tambahkan manual (README 7d)"
        fi
    fi
else
    echo "   WARN: ${_bp} tidak ditemukan"
fi

# ---------------------------------------------------------------------------
# Patch WPA3 (opsional).
# ---------------------------------------------------------------------------
cd "${TOP}/external/wpa_supplicant_8" 2>/dev/null || exit 0
_p="do_not_set_NL80211_WPA_VERSION_3.patch"
echo "== wpa_supplicant: ${_p}"
if curl -fsSL "https://raw.githubusercontent.com/KimelaZX/patches/sixteen/external/wpa_supplicant_8/${_p}" -o "/tmp/${_p}"; then
    if git apply --check "/tmp/${_p}" 2>/dev/null; then
        git apply "/tmp/${_p}" && echo "   OK: applied"
    elif git apply --check --reverse "/tmp/${_p}" 2>/dev/null; then
        echo "   OK: sudah ter-apply"
    else
        echo "   WARN: tidak apply bersih, lewati (opsional)"
    fi
fi
