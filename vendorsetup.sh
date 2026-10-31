# Shebang intentionally missing - do not run as a script, this file is sourced
# by build/envsetup.sh
#
# danYAAP build:
#   Every S666LN dependency is pulled by repo through
#   .repo/local_manifests/S666LN.xml. Cloning trees here would collide with
#   repo-managed paths (hardware/mediatek, device/mediatek/sepolicy_vndr) and
#   slow down every ". build/envsetup.sh".
#
#   The original LineageOS workflow (git clone + patch) is kept in
#   vendorsetup.sh.lineage for reference.
#
#   Patches that may still be required (fenrir-patched LK) live in
#   apply_fenrir_patches.sh - run it once after repo sync if the build does not
#   boot past the bootloader.

# ---------------------------------------------------------------------------
# Local workarounds for the danYAAP source tree.
# They are idempotent, so they also run safely after another "repo sync".
# ---------------------------------------------------------------------------

_danyaap_top="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"

# yaap/hardware_interfaces@seventeen, commit ca36b742 ("audio: Allow opting out
# of speaker_layout_channel_mask field") writes the select case as a *string*
# key ("true"), while device.mk sets the variable with soong_config_set_bool.
# Soong refuses the mix:
#
#   error: hardware/interfaces/audio/common/all-versions/default/Android.bp:
#   ... cflags: Expected all branches of a select on condition
#   soong_config_variable("android_hardware_audio",
#   "skip_speaker_layout_channel_mask_field") to have type bool, found string
#
# LineageOS upstream uses the unquoted bool key `true:` for the same variable,
# so restore the bool key here.
_danyaap_audio_bp="${_danyaap_top}/hardware/interfaces/audio/common/all-versions/default/Android.bp"
if [ -f "${_danyaap_audio_bp}" ] && \
   grep -q '^[[:space:]]*"true":.*SkipSpeakerLayoutChannelMaskField' "${_danyaap_audio_bp}"; then
    sed -i '/SkipSpeakerLayoutChannelMaskField/ s/^\([[:space:]]*\)"true":/\1true:/' "${_danyaap_audio_bp}"
    echo "danYAAP: patched ${_danyaap_audio_bp} (string select key -> bool select key)"
fi

# hardware/millennium/vndk defines libbinder-v32 as a 64-bit-only prebuilt, and
# hardware/lineage/compat (danYAAP fork) defines the same module for both ABIs.
# The two libbinder-v32.so files are byte-identical, and kati refuses the
# duplicate:
#
#   error: hardware/millennium/vndk:
#   MODULE.TARGET.SHARED_LIBRARIES.libbinder-v32 already defined by
#   hardware/lineage/compat.
#
# Keep compat's copy (arm + arm64) and rename the redundant millennium module so
# that it no longer collides.
_danyaap_mill_vndk_bp="${_danyaap_top}/hardware/millennium/vndk/Android.bp"
if [ -f "${_danyaap_mill_vndk_bp}" ] && \
   grep -q '^[[:space:]]*name: "libbinder-v32",' "${_danyaap_mill_vndk_bp}"; then
    sed -i 's/^\([[:space:]]*name: \)"libbinder-v32",/\1"libbinder-v32-millennium",/' "${_danyaap_mill_vndk_bp}"
    echo "danYAAP: renamed duplicate libbinder-v32 in hardware/millennium/vndk"
fi

# ---------------------------------------------------------------------------
# Cek dependensi hasil clone manual (pengganti "git clone" milik
# vendorsetup.sh lama). Kalau ada yang hilang, envsetup tetap jalan, build
# yang nanti berhenti dengan error "file not found" - pesan di bawah ini yang
# memberi tahu penyebabnya.
# ---------------------------------------------------------------------------
_danyaap_missing=""
for _danyaap_dep in \
    "device/itel/S666LN-kernel:dtbo.img" \
    "device/millennium/common-kernel:chihiro/Image.gz" \
    "vendor/itel/S666LN:S666LN-vendor.mk" \
    "vendor/itel/S666LN:BoardConfigVendor.mk" \
    "hardware/millennium:Android.bp" \
    "vendor/mediatek/ims:ims.mk" \
    "device/mediatek/sepolicy_vndr:SEPolicy.mk" \
    "hardware/mediatek:Android.bp"; do
    _danyaap_path="${_danyaap_dep%%:*}"
    _danyaap_file="${_danyaap_dep#*:}"
    [ -e "${_danyaap_top}/${_danyaap_path}/${_danyaap_file}" ] || \
        _danyaap_missing="${_danyaap_missing} ${_danyaap_path}"
done
if [ -n "${_danyaap_missing}" ]; then
    echo "danYAAP: PERINGATAN, dependensi belum ada:${_danyaap_missing}"
    echo "danYAAP: jalankan ./device/itel/S666LN/apply_changes.sh atau pasang"
    echo "danYAAP: .repo/local_manifests/S666LN.xml lalu repo sync."
fi

unset _danyaap_top _danyaap_audio_bp _danyaap_mill_vndk_bp
unset _danyaap_missing _danyaap_dep _danyaap_path _danyaap_file
