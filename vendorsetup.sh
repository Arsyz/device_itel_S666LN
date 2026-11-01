# Shebang intentionally missing - do not run as a script, this file is sourced
# by build/envsetup.sh
#
# danYAAP build for the itel RS4 (S666LN):
#   - clones the missing dependency trees (kernel, common kernel, vendor blobs,
#     hardware/millennium, vendor/mediatek/ims)
#   - applies the fenrir and WPA3 patches automatically
#   - registers the danyaap_build helper
#
# The original LineageOS workflow (plain "git clone" plus "curl | git am") is
# kept in vendorsetup.sh.lineage, and a close copy in vendorsetup.sh.v1.
#
#   Helper scripts:
#     danyaap_build          build + OTA zip (see build.sh)
#     apply_changes.sh       clone/prepare the dependencies outside envsetup
#     check_deps.sh          report the status of every dependency tree
#     apply_fenrir_patches.sh  patch the fenrir LK, run automatically below
#                              (DANYAAP_SKIP_FENRIR=1 to disable)

# ---------------------------------------------------------------------------
# Root of the source tree.
# ---------------------------------------------------------------------------
_danyaap_top="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"

# ---------------------------------------------------------------------------
# Drop the environment inherited from another source tree.
#
# A shell that previously used another tree still exports ANDROID_BUILD_TOP,
# ANDROID_PRODUCT_OUT, JAVA_HOME, PYTHONPATH, TARGET_PRODUCT and a PATH that
# points there. build/soong then reads global.go from that tree and envsetup
# dies with FileNotFoundError.
#
# The old tree is captured before the variables are unset, otherwise the PATH
# filter below would match every entry and wipe the whole PATH.
# ---------------------------------------------------------------------------
_danyaap_old_top="${ANDROID_BUILD_TOP:-}"

if [ -n "${_danyaap_old_top}" ] && [ "${_danyaap_old_top}" != "${_danyaap_top}" ]; then
    echo "danYAAP: dropping environment inherited from ${_danyaap_old_top}"

    for _danyaap_var in ANDROID_BUILD_TOP ANDROID_PRODUCT_OUT ANDROID_HOST_OUT \
                        ANDROID_HOST_OUT_TESTCASES ANDROID_TARGET_OUT_TESTCASES \
                        ANDROID_SOONG_HOST_OUT ANDROID_PYTHONPATH PYTHONPATH \
                        ANDROID_JAVA_HOME ANDROID_JAVA_TOOLCHAIN JAVA_HOME \
                        ASAN_SYMBOLIZER_PATH OUT OUT_DIR TARGET_PRODUCT \
                        TARGET_BUILD_VARIANT TARGET_RELEASE; do
        unset "${_danyaap_var}"
    done
    unset _danyaap_var

    # Remove the old tree from PATH, keep every other entry untouched.
    _danyaap_new_path=""
    _danyaap_ifs="${IFS}"
    IFS=':'
    for _danyaap_entry in ${PATH}; do
        case "${_danyaap_entry}" in
            "${_danyaap_old_top}"*) ;;
            "") ;;
            *) _danyaap_new_path="${_danyaap_new_path:+${_danyaap_new_path}:}${_danyaap_entry}" ;;
        esac
    done
    IFS="${_danyaap_ifs}"

    # Safety net: never publish a PATH without the standard system folders.
    case "${_danyaap_new_path}" in
        */bin:*|*/bin) ;;
        *) echo "danYAAP: keeping the original PATH (filtering would break it)"
           _danyaap_new_path="${PATH}" ;;
    esac

    export PATH="${_danyaap_new_path}"
    unset _danyaap_new_path _danyaap_ifs _danyaap_entry
fi
unset _danyaap_old_top

# ---------------------------------------------------------------------------
# Local workarounds for the danYAAP source tree.
# They are idempotent, so they also run safely after another "repo sync".
# ---------------------------------------------------------------------------

# yaap/hardware_interfaces@seventeen, commit ca36b742 ("audio: Allow opting out
# of speaker_layout_channel_mask field") writes the select case as a *string*
# key ("true"), while device.mk sets the variable with soong_config_set_bool.
# Soong refuses the mix:
#
#   error: hardware/interfaces/audio/common/all-versions/default/Android.bp:
#   select() cannot be used with a string key
#
# Fix: turn the string key into a bool key, so the select matches the value
# that soong_config_set_bool actually produces.
_danyaap_audio_bp="${_danyaap_top}/hardware/interfaces/audio/common/all-versions/default/Android.bp"
if [ -f "${_danyaap_audio_bp}" ] && \
   grep -q '^[[:space:]]*"true":.*SkipSpeakerLayoutChannelMaskField' "${_danyaap_audio_bp}"; then
    sed -i '/SkipSpeakerLayoutChannelMaskField/ s/^\([[:space:]]*\)"true":/\1true:/' "${_danyaap_audio_bp}"
    echo "danYAAP: patched ${_danyaap_audio_bp} (string select key -> bool select key)"
fi

# hardware/millennium/vndk declares libbinder-v32, which collides with the
# module of the same name in hardware/lineage/compat. Rename the millennium
# copy; the two shared objects are byte identical.
_danyaap_mill_vndk_bp="${_danyaap_top}/hardware/millennium/vndk/Android.bp"
if [ -f "${_danyaap_mill_vndk_bp}" ] && \
   grep -q '^[[:space:]]*name: "libbinder-v32",' "${_danyaap_mill_vndk_bp}"; then
    sed -i 's/^\([[:space:]]*name: \)"libbinder-v32",/\1"libbinder-v32-millennium",/' "${_danyaap_mill_vndk_bp}"
    echo "danYAAP: renamed duplicate libbinder-v32 in hardware/millennium/vndk"
fi

# ---------------------------------------------------------------------------
# Clone the dependency trees that are not part of the danYAAP manifest.
#
# The manifest (repo sync) owns hardware/mediatek and
# device/mediatek/sepolicy_vndr, so those two are never cloned here.
#
# For every tree:
#   - file already present -> skipped
#   - already a git repo   -> fetch + checkout the wanted branch
#   - empty or missing     -> git clone
# ---------------------------------------------------------------------------

# _danyaap_need <path> <sentinel-file> <branch> <url>
_danyaap_need() {
    local path="$1" file="$2" branch="$3" url="$4"
    local full="${_danyaap_top}/${path}"

    if [ -e "${full}/${file}" ]; then
        echo "danYAAP: OK       ${path} (${file} present)"
        return 0
    fi

    if [ -d "${full}/.git" ]; then
        echo "danYAAP: update   ${path} (${branch})"
        if ( cd "${full}" && git fetch -q origin "${branch}" && \
             git checkout -q -B "${branch}" "origin/${branch}" ) 2>&1; then
            if [ -e "${full}/${file}" ]; then
                echo "danYAAP: OK       ${path} (${file} present)"
                return 0
            fi
        fi
        echo "danYAAP: FAILED   update ${path}"
        return 1
    fi

    if [ -d "${full}" ] && [ -n "$(ls -A "${full}" 2>/dev/null)" ]; then
        echo "danYAAP: FAILED   ${path} exists but is not a git repo (${file} missing)"
        echo "danYAAP:          fix it with: rm -rf ${path} && ./device/itel/S666LN/apply_changes.sh"
        return 1
    fi

    echo "danYAAP: cloning  ${path} (${branch})"
    if ( cd "${_danyaap_top}" && git clone -b "${branch}" "${url}" "${path}" ) 2>&1 | tail -n 5 | sed 's/^/danYAAP:          /'; then
        if [ -e "${full}/${file}" ]; then
            echo "danYAAP: OK       ${path} (${file} present)"
            return 0
        fi
    fi
    echo "danYAAP: FAILED   clone ${path}"
    return 1
}

_danyaap_need "device/itel/S666LN-kernel"        dtbo.img          sixteen       "https://github.com/KimelaZX/device_itel_S666LN-kernel"
_danyaap_need "device/millennium/common-kernel"  chihiro/Image.gz  seventeen     "https://github.com/MillenniumOSS/android_device_millennium_common-kernel"
_danyaap_need "vendor/itel/S666LN"               S666LN-vendor.mk  lineage-24.0  "https://github.com/TatankSutarman/vendor_itel_S666LN"
_danyaap_need "hardware/millennium"              Android.bp        seventeen     "https://github.com/MillenniumOSS/android_hardware_millennium"
_danyaap_need "vendor/mediatek/ims"              ims.mk            seventeen     "https://github.com/MillenniumOSS/android_vendor_mediatek_ims"

# The common kernel tree stores its blobs with Git LFS. When the LFS objects
# are not reachable, clone it again without the LFS filter so the kernel
# headers are still complete.
if [ ! -e "${_danyaap_top}/device/millennium/common-kernel/chihiro/Image.gz" ]; then
    echo "danYAAP: retrying the common-kernel clone without the Git LFS filter"
    ( cd "${_danyaap_top}/device" && rm -rf millennium/common-kernel
      git -c filter.lfs.smudge= -c filter.lfs.required=false \
          clone -b seventeen https://github.com/MillenniumOSS/android_device_millennium_common-kernel \
          millennium/common-kernel ) > /dev/null 2>&1
    [ -e "${_danyaap_top}/device/millennium/common-kernel/chihiro/Image.gz" ] && \
        echo "danYAAP: OK       device/millennium/common-kernel (chihiro/Image.gz present)"
fi

# Final status of every tree that has to be present for the build.
for _danyaap_dep in \
    "device/itel/S666LN-kernel:dtbo.img" \
    "device/millennium/common-kernel:chihiro/Image.gz" \
    "vendor/itel/S666LN:S666LN-vendor.mk" \
    "hardware/millennium:Android.bp" \
    "vendor/mediatek/ims:ims.mk"; do
    _danyaap_path="${_danyaap_dep%%:*}"
    _danyaap_file="${_danyaap_dep#*:}"
    if [ ! -e "${_danyaap_top}/${_danyaap_path}/${_danyaap_file}" ]; then
        echo "danYAAP: WARNING  ${_danyaap_path} is incomplete (${_danyaap_file} missing)"
        echo "danYAAP:          fix it with:"
        echo "danYAAP:          rm -rf ${_danyaap_path} && ./device/itel/S666LN/apply_changes.sh"
    fi
done

# The manifest owned trees are only reported, never cloned here.
for _danyaap_dep in \
    "device/mediatek/sepolicy_vndr:SEPolicy.mk" \
    "hardware/mediatek:Android.bp"; do
    _danyaap_path="${_danyaap_dep%%:*}"
    _danyaap_file="${_danyaap_dep#*:}"
    [ -e "${_danyaap_top}/${_danyaap_path}/${_danyaap_file}" ] || \
        echo "danYAAP: WARNING  ${_danyaap_path} is missing - run repo sync"
done

# Helper build (adds the ota target so the ROM zip is really produced).
if [ -f "${_danyaap_top}/device/itel/S666LN/build.sh" ]; then
    . "${_danyaap_top}/device/itel/S666LN/build.sh"
fi

# ---------------------------------------------------------------------------
# Fenrir (patched LK) and WPA3 patches.
#
# The MillenniumOSS patches were written against AOSP/BLAM, while the danYAAP
# system/core is an Android 17 rebase, so the hunk offsets do not match and
# "git apply" refuses them. apply_fenrir_patches.sh therefore matches the
# code by pattern and is idempotent.
#
# If the device still shows "dm-verity corrupt" or a red AVB state after
# flashing, check the "danYAAP: fenrir" lines: every patch must report OK.
# ---------------------------------------------------------------------------
if [ "${DANYAAP_SKIP_FENRIR:-0}" != "1" ] && \
   [ -f "${_danyaap_top}/device/itel/S666LN/apply_fenrir_patches.sh" ]; then
    bash "${_danyaap_top}/device/itel/S666LN/apply_fenrir_patches.sh" | \
        sed 's/^/danYAAP: fenrir /'
fi

# Patch 0002 (fastbootd) only takes effect with the soong config variable
# "fastbootd:bypass_lock_state" set to true.
if [ "${DANYAAP_SKIP_FENRIR:-0}" != "1" ] && \
   grep -q 'FASTBOOT_BYPASS_LOCK_STATE' "${_danyaap_top}/system/core/fastboot/device/utility.cpp" 2>/dev/null && \
   ! grep -q 'bypass_lock_state' "${_danyaap_top}/device/itel/S666LN/BoardConfig.mk" 2>/dev/null; then
    printf '\n# fenrir: fastbootd always reports the device as unlocked (system/core patch 0002)\n$(call soong_config_set_bool,fastbootd,bypass_lock_state,true)\n' \
        >> "${_danyaap_top}/device/itel/S666LN/BoardConfig.mk"
    echo "danYAAP: fenrir fastbootd bypass_lock_state added to BoardConfig.mk"
fi

unset -f _danyaap_need 2>/dev/null
unset _danyaap_top _danyaap_audio_bp _danyaap_mill_vndk_bp
unset _danyaap_dep _danyaap_path _danyaap_file
