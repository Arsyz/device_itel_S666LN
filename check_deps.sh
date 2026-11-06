#!/usr/bin/env bash
#
# Report the status of the S666LN dependencies for danYAAP 17.
#
#   ./device/itel/S666LN/check_deps.sh
#
# Nothing is changed, only reported. It shows which trees are complete,
# which ones are still missing, and which ones are not a git repo.
#
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP="$(cd "${HERE}/../../.." && pwd)"
cd "${TOP}" || exit 1

# path | sentinel-file | branch | owner
DEPS="
device/itel/S666LN-kernel|dtbo.img|sixteen|auto
device/millennium/common-kernel|chihiro/Image.gz|seventeen|auto
vendor/itel/S666LN|S666LN-vendor.mk|lineage-24.0|auto
hardware/millennium|Android.bp|sixteen-no_vndk|auto
vendor/mediatek/ims|ims.mk|seventeen|auto
hardware/dolby|dolby.mk|16|auto
device/mediatek/sepolicy_vndr|SEPolicy.mk|seventeen|manifest
hardware/mediatek|Android.bp|seventeen|manifest
"

printf '%-9s %-34s %-12s %-9s %s\n' STATUS PATH BRANCH OWNER NOTE
printf '%s\n' "------------------------------------------------------------------------------------------"

echo "${DEPS}" | while IFS='|' read -r path file branch owner; do
    [ -z "${path}" ] && continue
    if [ -e "${path}/${file}" ]; then
        status="OK"
        if [ -d "${path}/.git" ]; then
            cur="$( cd "${path}" && git rev-parse --abbrev-ref HEAD 2>/dev/null )"
            note="branch=${cur}"
            [ "${cur}" != "${branch}" ] && note="${note} (expected ${branch})"
        else
            note="not a git repo"
        fi
    elif [ -d "${path}/.git" ]; then
        status="EMPTY"
        note="git repo but ${file} missing"
    elif [ -d "${path}" ] && [ -n "$(ls -A "${path}" 2>/dev/null)" ]; then
        status="ODD"
        note="has files but is not a git repo"
    else
        status="MISSING"
        note="not cloned yet"
    fi
    printf '%-9s %-34s %-12s %-9s %s\n' "${status}" "${path}" "${branch}" "${owner}" "${note}"
done

echo
echo "Notes:"
echo "  auto     = cloned automatically by vendorsetup.sh"
echo "  manifest = owned by repo sync (do not clone it manually)"
echo
echo "To fix a MISSING or EMPTY tree:"
echo "  rm -rf <path> && ./device/itel/S666LN/apply_changes.sh"
