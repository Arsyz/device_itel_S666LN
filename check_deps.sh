#!/usr/bin/env bash
#
# Cek status dependensi S666LN untuk danYAAP 17.
#
#   ./device/itel/S666LN/check_deps.sh
#
# Tidak mengubah apa pun, hanya melaporkan. Berguna untuk melihat tree mana
# yang sudah lengkap, mana yang masih kosong, dan mana yang bukan git repo.
#
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP="$(cd "${HERE}/../../.." && pwd)"
cd "${TOP}" || exit 1

# path | file-pengecek | branch | url | pemilik
DEPS="
device/itel/S666LN-kernel|dtbo.img|sixteen|https://github.com/KimelaZX/device_itel_S666LN-kernel|auto
device/millennium/common-kernel|chihiro/Image.gz|seventeen|https://github.com/MillenniumOSS/android_device_millennium_common-kernel|auto
vendor/itel/S666LN|S666LN-vendor.mk|lineage-24.0|https://github.com/TatankSutarman/vendor_itel_S666LN|auto
hardware/millennium|Android.bp|seventeen|https://github.com/MillenniumOSS/android_hardware_millennium|auto
vendor/mediatek/ims|ims.mk|seventeen|https://github.com/MillenniumOSS/android_vendor_mediatek_ims|auto
device/mediatek/sepolicy_vndr|SEPolicy.mk|seventeen|https://github.com/MillenniumOSS/android_device_mediatek_sepolicy_vndr|manifest
hardware/mediatek|Android.bp|seventeen|https://github.com/MillenniumOSS/android_hardware_mediatek|manifest
"

RC=0
printf '%-8s %-34s %-12s %-10s %s\n' STATUS PATH BRANCH PEMILIK CATATAN
printf '%s\n' "----------------------------------------------------------------------------------------"

echo "${DEPS}" | while IFS='|' read -r path file branch url owner; do
    [ -z "${path}" ] && continue
    if [ -e "${path}/${file}" ]; then
        status="OK"
        note="lengkap"
        if [ -d "${path}/.git" ]; then
            cur="$( cd "${path}" && git rev-parse --abbrev-ref HEAD 2>/dev/null )"
            note="branch=${cur}"
            [ "${cur}" != "${branch}" ] && note="${note} (harusnya ${branch})"
        else
            note="bukan git repo"
        fi
    elif [ -d "${path}/.git" ]; then
        status="KOSONG"
        note="git repo tapi ${file} hilang"
    elif [ -d "${path}" ] && [ -n "$(ls -A "${path}" 2>/dev/null)" ]; then
        status="ANEH"
        note="ada isinya tapi bukan git repo"
    else
        status="HILANG"
        note="belum di-clone"
    fi
    printf '%-8s %-34s %-12s %-10s %s\n' "${status}" "${path}" "${branch}" "${owner}" "${note}"
done

echo
echo "Catatan:"
echo "  auto    = di-clone otomatis oleh vendorsetup.sh"
echo "  manifest = dikelola repo sync (jangan di-clone manual)"
echo
echo "Perbaiki yang HILANG/KOSONG:"
echo "  rm -rf <path> && ./device/itel/S666LN/apply_changes.sh"
