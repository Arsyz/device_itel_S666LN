#!/usr/bin/env bash
#
# Prepare the S666LN dependencies for danYAAP 17.
# Replaces the "git clone" block of vendorsetup.sh. Run it once after
# "repo sync":
#
#   ./device/itel/S666LN/apply_changes.sh
#
# The script is idempotent: a tree that is already complete is skipped, and a
# tree that is a git repo without the expected file is updated in place.
#
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP="$(cd "${HERE}/../../.." && pwd)"
cd "${TOP}" || exit 1

echo "== source root: ${TOP}"

# need <path> <sentinel-file> <branch> <url>
need() {
    local path="$1" file="$2" branch="$3" url="$4"
    if [ -e "${path}/${file}" ]; then
        echo "OK       ${path}"
        return 0
    fi
    if [ -d "${path}/.git" ]; then
        echo "UPDATE   ${path} (${branch})"
        ( cd "${path}" && git fetch -q origin "${branch}" && \
          git checkout -q -B "${branch}" "origin/${branch}" ) || return 1
        if [ -e "${path}/${file}" ]; then
            echo "OK       ${path}"
            return 0
        fi
        echo "   WARNING: ${path} is still incomplete after the update."
        return 1
    fi
    echo "CLONE    ${path} (${branch})"
    if [ -d "${path}" ] && [ -n "$(ls -A "${path}" 2>/dev/null)" ]; then
        echo "   WARNING: ${path} exists but is not a git repo."
        echo "   Remove it and run this script again."
        return 1
    fi
    [ -d "${path}" ] && rmdir "${path}" 2>/dev/null
    mkdir -p "$(dirname "${path}")"
    git clone -b "${branch}" "${url}" "${path}" || return 1
    if [ ! -e "${path}/${file}" ]; then
        echo "   WARNING: ${path} was cloned but ${file} is missing."
        return 1
    fi
}

RC=0
need device/itel/S666LN-kernel        dtbo.img          sixteen      https://github.com/KimelaZX/device_itel_S666LN-kernel            || RC=1
need device/millennium/common-kernel  chihiro/Image.gz  seventeen    https://github.com/MillenniumOSS/android_device_millennium_common-kernel || RC=1
need vendor/itel/S666LN               S666LN-vendor.mk  lineage-24.0 https://github.com/TatankSutarman/vendor_itel_S666LN             || RC=1
need hardware/millennium              Android.bp        sixteen-no_vndk https://github.com/MillenniumOSS/android_hardware_millennium  || RC=1
need vendor/mediatek/ims              ims.mk            seventeen    https://github.com/MillenniumOSS/android_vendor_mediatek_ims       || RC=1
need hardware/dolby                   dolby.mk          16           https://github.com/Ghosuto/hardware_dolby                         || RC=1

# Only a note: the danYAAP manifest already provides these two trees.
if [ ! -e device/mediatek/sepolicy_vndr/SEPolicy.mk ]; then
    echo "NOTE     device/mediatek/sepolicy_vndr is missing (usually provided by the danYAAP manifest)"
fi
if [ ! -e hardware/mediatek/Android.bp ]; then
    echo "NOTE     hardware/mediatek is missing (usually provided by the danYAAP manifest)"
fi

echo
echo "== status of every dependency:"
./device/itel/S666LN/check_deps.sh

echo
if [ "${RC}" -ne 0 ]; then
    echo "== DONE with problems."
    echo "   If a CLONE failed, the private repository needs auth:"
    echo "     gh auth login && gh auth setup-git"
    exit 1
fi
echo "== Done. Next:"
echo "   . build/envsetup.sh"
echo "   lunch yaap_S666LN-cp2a-userdebug"
echo "   danyaap_build"
