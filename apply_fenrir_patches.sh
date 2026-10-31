#!/usr/bin/env bash
#
# Apply the system/core patches required when the itel RS4 runs a
# fenrir-patched LK (custom bootloader). Only needed if the ROM gets stuck on
# the bootloader / AVB red state after flashing.
#
# Usage: ./device/itel/S666LN/apply_fenrir_patches.sh
#
set -u

TOP="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
PATCH_BRANCH="sixteen"
BASE="https://raw.githubusercontent.com/MillenniumOSS/patches/${PATCH_BRANCH}/system/core"

PATCHES=(
    "0001-libfs_avb-Allow-LKs-patched-with-fenrir-to-boot-on-A.patch"
    "0002-fastbootd-Always-return-false-for-GetDeviceLockStatu.patch"
)

cd "${TOP}/system/core" || { echo "ERROR: system/core tidak ditemukan di ${TOP}"; exit 1; }

for p in "${PATCHES[@]}"; do
    echo "== ${p}"
    if ! curl -fsSL "${BASE}/${p}" -o "/tmp/${p}"; then
        echo "   WARN: gagal download, lewati"
        continue
    fi
    if git apply --check "/tmp/${p}" 2>/dev/null; then
        git apply "/tmp/${p}" && echo "   OK: applied"
    elif git apply --check --reverse "/tmp/${p}" 2>/dev/null; then
        echo "   OK: sudah ter-apply"
    else
        echo "   WARN: tidak apply bersih (source sudah berbeda)."
        echo "   Coba manual: git apply --3way /tmp/${p}"
    fi
done

cd "${TOP}/external/wpa_supplicant_8" || exit 0
p="do_not_set_NL80211_WPA_VERSION_3.patch"
echo "== wpa_supplicant: ${p}"
if curl -fsSL "https://raw.githubusercontent.com/KimelaZX/patches/sixteen/external/wpa_supplicant_8/${p}" -o "/tmp/${p}"; then
    if git apply --check "/tmp/${p}" 2>/dev/null; then
        git apply "/tmp/${p}" && echo "   OK: applied"
    elif git apply --check --reverse "/tmp/${p}" 2>/dev/null; then
        echo "   OK: sudah ter-apply"
    else
        echo "   WARN: tidak apply bersih, lewati (opsional)"
    fi
fi

# ---------------------------------------------------------------------------
# String verity di ramdisk recovery.
#
# Android 15+ memakai string AVB untuk memutuskan alur boot recovery
# (sebelumnya "dm-verity device corrupted"). LK yang di-patch fenrir membaca
# string ini; kalau nilainya tidak sesuai, device bisa berhenti dengan
# "dm-verity corrupt" setelah sideload ROM baru.
#
# Patch 0001 di atas hanya mengubah fs_mgr/libfs_avb/util.cpp
# (IsDeviceUnlocked), jadi bagian ini yang memastikan stringnya ada di
# sumber yang membangun ramdisk recovery.
# ---------------------------------------------------------------------------
RAMDISK_BOOT_CPP="${TOP}/system/core/fs_mgr/libfs_avb/fs_avb.cpp"

if [ -f "${RAMDISK_BOOT_CPP}" ]; then
    echo "== cek string verity di ${RAMDISK_BOOT_CPP}"
    if grep -q 'avb\.1\.recovery=1' "${RAMDISK_BOOT_CPP}"; then
        echo "   OK: string avb.1.recovery=1 sudah ada"
    elif grep -q 'dm-verity device corrupted' "${RAMDISK_BOOT_CPP}"; then
        sed -i 's/dm-verity device corrupted/avb.1.recovery=1/' "${RAMDISK_BOOT_CPP}"
        echo "   OK: diganti ke avb.1.recovery=1"
    else
        echo "   NOTE: string tidak ditemukan, versi source mungkin berbeda - lewati."
    fi
else
    echo "== cek string verity: ${RAMDISK_BOOT_CPP} tidak ada, lewati"
fi

