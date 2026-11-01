#!/bin/bash

#Clone Device Kernel Tree
git clone -b sixteen https://github.com/KimelaZX/device_itel_S666LN-kernel device/itel/S666LN-kernel

#Clone Common Kernel Tree
git clone -b seventeen https://github.com/MillenniumOSS/android_device_millennium_common-kernel device/millennium/common-kernel

#Clone Vendor Tree
git clone -b lineage-24.0 https://github.com/TatankSutarman/vendor_itel_S666LN vendor/itel/S666LN

#Clone Hardware Mediatek Tree
# NOT cloned on purpose: this path is owned by the danYAAP manifest (repo sync).
# A manual clone here creates a nested git repo that "repo sync" overwrites.
# git clone -b seventeen https://github.com/MillenniumOSS/android_hardware_mediatek hardware/mediatek

#Clone Hardware Millenium Tree
git clone https://github.com/MillenniumOSS/android_hardware_millennium -b seventeen hardware/millennium

#Clone Millenium IMS Tree
git clone -b seventeen https://github.com/MillenniumOSS/android_vendor_mediatek_ims vendor/mediatek/ims

#Clone Millenium Mediatek Sepol
# NOT cloned on purpose, same reason as hardware/mediatek above.
# git clone -b seventeen https://github.com/MillenniumOSS/android_device_mediatek_sepolicy_vndr device/mediatek/sepolicy_vndr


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

# ---------------------------------------------------------------------------
# danYAAP only
# ---------------------------------------------------------------------------

_danyaap_top="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"

# "git am" above cannot work here: the MillenniumOSS patches target
# AOSP/BLAM, while the danYAAP system/core is an Android 17 rebase, so the
# hunk offsets do not match. This script rewrites the same lines by pattern.
if [ "${DANYAAP_SKIP_FENRIR:-0}" != "1" ] && \
   [ -f "${_danyaap_top}/device/itel/S666LN/apply_fenrir_patches.sh" ]; then
    bash "${_danyaap_top}/device/itel/S666LN/apply_fenrir_patches.sh" | sed 's/^/- fenrir /'
fi

# Patch 0002 only takes effect with this soong variable.
if [ "${DANYAAP_SKIP_FENRIR:-0}" != "1" ] && \
   grep -q 'FASTBOOT_BYPASS_LOCK_STATE' "${_danyaap_top}/system/core/fastboot/device/utility.cpp" 2>/dev/null && \
   ! grep -q 'bypass_lock_state' "${_danyaap_top}/device/itel/S666LN/BoardConfig.mk" 2>/dev/null; then
    printf '\n# fenrir: fastbootd always reports unlocked (system/core patch 0002)\n$(call soong_config_set_bool,fastbootd,bypass_lock_state,true)\n' \
        >> "${_danyaap_top}/device/itel/S666LN/BoardConfig.mk"
    echo "- Added fastbootd bypass_lock_state"
fi

# Drop the environment of a previously used tree (for example ~/lunaris).
# Without this, build/soong reads global.go from that tree and envsetup stops
# with FileNotFoundError.
#
# build/envsetup.sh keeps a copy of the environment in _envsetup_save_* and
# restores it on every source, so those copies have to go as well. Only the
# variables are touched, PATH stays untouched so no tool can get lost.
if [ -n "${ANDROID_BUILD_TOP:-}" ] && [ "${ANDROID_BUILD_TOP}" != "${_danyaap_top}" ]; then
    echo "- Dropping environment of ${ANDROID_BUILD_TOP}"
    for _danyaap_var in ANDROID_BUILD_TOP ANDROID_PRODUCT_OUT ANDROID_HOST_OUT \
                        ANDROID_HOST_OUT_TESTCASES ANDROID_TARGET_OUT_TESTCASES \
                        ANDROID_SOONG_HOST_OUT ANDROID_PYTHONPATH PYTHONPATH \
                        ANDROID_JAVA_HOME ANDROID_JAVA_TOOLCHAIN JAVA_HOME \
                        ASAN_SYMBOLIZER_PATH OUT OUT_DIR TARGET_PRODUCT \
                        TARGET_BUILD_VARIANT TARGET_RELEASE; do
        unset "${_danyaap_var}"
        unset "_envsetup_save_${_danyaap_var}"
        unset "_envsetup_reset_${_danyaap_var}"
    done
    unset _danyaap_var
    # Point the build at this tree again, but only when the path is valid.
    if [ -d "${_danyaap_top}" ]; then
        export ANDROID_BUILD_TOP="${_danyaap_top}"
    else
        unset ANDROID_BUILD_TOP
    fi
fi

# hardware/interfaces: the select key is a string, but device.mk sets the
# value with soong_config_set_bool, so Soong rejects the mix.
if grep -q '^[[:space:]]*"true":.*SkipSpeakerLayoutChannelMaskField' "${_danyaap_top}/hardware/interfaces/audio/common/all-versions/default/Android.bp" 2>/dev/null; then
    sed -i '/SkipSpeakerLayoutChannelMaskField/ s/^\([[:space:]]*\)"true":/\1true:/' "${_danyaap_top}/hardware/interfaces/audio/common/all-versions/default/Android.bp"
    echo "- Patched skip_speaker_layout_channel_mask_field"
fi

# hardware/millennium/vndk declares libbinder-v32, which collides with the
# module of the same name in hardware/lineage/compat.
if grep -q '^[[:space:]]*name: "libbinder-v32",' "${_danyaap_top}/hardware/millennium/vndk/Android.bp" 2>/dev/null; then
    sed -i 's/^\([[:space:]]*name: \)"libbinder-v32",/\1"libbinder-v32-millennium",/' "${_danyaap_top}/hardware/millennium/vndk/Android.bp"
    echo "- Renamed duplicate libbinder-v32"
fi

# danyaap_build helper
if [ -f "${_danyaap_top}/device/itel/S666LN/build.sh" ]; then
    . "${_danyaap_top}/device/itel/S666LN/build.sh"
fi

unset _danyaap_top
