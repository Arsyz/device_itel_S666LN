#!/usr/bin/env bash
#
# Setup dependensi S666LN untuk danYAAP 17.
# Pengganti bagian "git clone" milik vendorsetup.sh lama (lihat
# vendorsetup.sh.lineage). Jalankan SEKALI setelah repo sync, dari device tree:
#
#   ./device/itel/S666LN/apply_changes.sh
#
# atau dari mana saja dengan path absolut. Script ini idempotent: folder yang
# sudah berisi data yang benar akan dilewati.
#
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP="$(cd "${HERE}/../../.." && pwd)"
cd "${TOP}" || exit 1

echo "== root source: ${TOP}"

# butuh <path> <file-pengecek> <branch> <url>
butuh() {
    local path="$1" file="$2" branch="$3" url="$4"
    if [ -e "${path}/${file}" ]; then
        echo "OK       ${path}"
        return 0
    fi
    if [ -d "${path}/.git" ]; then
        echo "UPDATE   ${path} (${branch})"
        ( cd "${path}" && git fetch -q origin "${branch}" && \
          git checkout -q -B "${branch}" "origin/${branch}" ) || return 1
        [ -e "${path}/${file}" ] && return 0
        echo "   WARN: ${path} masih tidak lengkap setelah update."
        return 1
    fi
    echo "CLONE    ${path} (${branch})"
    if [ -d "${path}" ] && [ -n "$(ls -A "${path}" 2>/dev/null)" ]; then
        echo "   WARN: ${path} ada tapi kosong/tidak lengkap - dilewati."
        echo "   Hapus manual lalu jalankan ulang script ini."
        return 1
    fi
    [ -d "${path}" ] && rmdir "${path}" 2>/dev/null
    mkdir -p "$(dirname "${path}")"
    git clone -b "${branch}" "${url}" "${path}" || return 1
    [ -e "${path}/${file}" ] || {
        echo "   WARN: ${path} ter-clone tapi ${file} tidak ada."
        return 1
    }
}

RC=0
butuh device/itel/S666LN-kernel        dtbo.img          sixteen      https://github.com/KimelaZX/device_itel_S666LN-kernel            || RC=1
butuh device/millennium/common-kernel  chihiro/Image.gz  seventeen    https://github.com/MillenniumOSS/android_device_millennium_common-kernel || RC=1
butuh vendor/itel/S666LN               S666LN-vendor.mk  lineage-24.0 https://github.com/TatankSutarman/vendor_itel_S666LN             || RC=1
butuh hardware/millennium              Android.bp        seventeen    https://github.com/MillenniumOSS/android_hardware_millennium      || RC=1
butuh vendor/mediatek/ims              ims.mk            seventeen    https://github.com/MillenniumOSS/android_vendor_mediatek_ims       || RC=1

# Hanya sebagai cadangan: manifest danYAAP sudah menyediakan dua tree ini.
if [ ! -e device/mediatek/sepolicy_vndr/SEPolicy.mk ]; then
    echo "NOTE     device/mediatek/sepolicy_vndr tidak ada (biasanya dari manifest danYAAP)"
fi
if [ ! -e hardware/mediatek/Android.bp ]; then
    echo "NOTE     hardware/mediatek tidak ada (biasanya dari manifest danYAAP)"
fi

# Patch fenrir (LK) hanya kalau belum terpasang. Tidak dipaksa.
if [ -x "${HERE}/apply_fenrir_patches.sh" ]; then
    echo
    echo "== opsional: patch fenrir LK"
    echo "   jalankan ./device/itel/S666LN/apply_fenrir_patches.sh kalau device"
    echo "   berhenti di bootloader / AVB merah setelah flash."
fi

echo
if [ "${RC}" -ne 0 ]; then
    echo "== SELESAI dengan masalah."
    echo "   Kalau ada yang CLONE gagal, repo private butuh auth:"
    echo "     gh auth login && gh auth setup-git"
    echo "   Cek status tiap dependensi:"
    echo "     ./device/itel/S666LN/check_deps.sh"
    exit 1
fi
echo "== Selesai. Lanjut:"
echo "   . build/envsetup.sh"
echo "   lunch yaap_S666LN-cp2a-userdebug"
echo "   mka yaap"
