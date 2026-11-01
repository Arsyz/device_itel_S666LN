# Shebang intentionally missing - do not run as a script, this file is sourced
# by build/envsetup.sh
#
# danYAAP build:
#   Dependensi S666LN (kernel prebuilt, MCK, blobs, hardware/millennium,
#   vendor/mediatek/ims) di-clone otomatis di bawah kalau belum ada.
#   hardware/mediatek dan device/mediatek/sepolicy_vndr TIDAK di-clone karena
#   dikelola manifest danYAAP lewat repo sync.
#
#   Versi LineageOS asli (git clone + patch) disimpan di vendorsetup.sh.lineage.
#
#   Helper tambahan:
#     danyaap_build          build + OTA zip (lihat build.sh)
#     apply_changes.sh       clone/siapkan dependensi di luar envsetup
#     apply_fenrir_patches.sh  patch LK fenrir, dijalankan otomatis di bawah
#                              (DANYAAP_SKIP_FENRIR=1 untuk mematikan)

# ---------------------------------------------------------------------------
# Bersihkan sisa environment tree lain.
#
# Kalau shell ini sebelumnya pernah memakai tree lain (misal ~/lunaris), semua
# variabel ANDROID_*/OUT/JAVA_HOME/PYTHONPATH masih menunjuk ke sana. Akibatnya
# "get_clang_version.py" membaca global.go dari tree lama dan envsetup berhenti
# dengan FileNotFoundError. Satu kali source di shell baru sudah menghapusnya,
# dan blok ini membuat source berikutnya tidak pernah tercemar lagi.
# ---------------------------------------------------------------------------
if [ -n "${ANDROID_BUILD_TOP:-}" ] && [ "${ANDROID_BUILD_TOP}" != "${_danyaap_top}" ]; then
    echo "danYAAP: membuang environment dari ${ANDROID_BUILD_TOP}"
    for _danyaap_var in ANDROID_BUILD_TOP ANDROID_PRODUCT_OUT ANDROID_HOST_OUT \
                        ANDROID_HOST_OUT_TESTCASES ANDROID_TARGET_OUT_TESTCASES \
                        ANDROID_SOONG_HOST_OUT ANDROID_PYTHONPATH PYTHONPATH \
                        ANDROID_JAVA_HOME ANDROID_JAVA_TOOLCHAIN JAVA_HOME \
                        ASAN_SYMBOLIZER_PATH OUT OUT_DIR TARGET_PRODUCT \
                        TARGET_BUILD_VARIANT TARGET_RELEASE; do
        unset "${_danyaap_var}"
    done
    unset _danyaap_var
    # PATH masih memuat bin tree lama -> buang entri yang bukan milik danYAAP.
    # Entri relatif (mis. build/soong/bin) menjadikan PATH relatif terhadap cwd;
    # jalankan blok ini di dalam lingkup "pushd" sehingga cwd kembali seperti
    # semula, hanya saja PATH-nya sudah bersih.
    _danyaap_old="${ANDROID_BUILD_TOP:-}"
    _danyaap_path=""
    pushd "${_danyaap_top}" >/dev/null 2>&1 || true
    _danyaap_ifs="${IFS}"; IFS=':'
    for _danyaap_entry in ${PATH}; do
        case "${_danyaap_entry}" in
            "${_danyaap_old}"*) ;;
            "") ;;
            *) _danyaap_path="${_danyaap_path:+${_danyaap_path}:}${_danyaap_entry}" ;;
        esac
    done
    IFS="${_danyaap_ifs}"
    popd >/dev/null 2>&1 || true
    export PATH="${_danyaap_path}"
    unset _danyaap_path _danyaap_ifs _danyaap_entry _danyaap_old
fi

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
# Clone otomatis dependensi yang belum ada (setara git clone di
# vendorsetup.sh.lineage), supaya ". build/envsetup.sh" selalu menyiapkan
# kernel, blobs, dan hardware tree sendiri.
#
# Aturan:
#   - folder belum ada / kosong            -> git clone
#   - folder sudah jadi git repo           -> fetch + checkout branch (self-heal)
#   - folder ada tapi bukan git repo       -> dilaporkan, tidak dihapus
#   - hardware/mediatek + device/mediatek/sepolicy_vndr tidak pernah di-clone
#     karena dikelola manifest danYAAP (repo sync).
# ---------------------------------------------------------------------------

# _danyaap_need <path> <file-pengecek> <branch> <url>
_danyaap_need() {
    local path="$1" file="$2" branch="$3" url="$4"
    local full="${_danyaap_top}/${path}"

    if [ -e "${full}/${file}" ]; then
        echo "danYAAP: OK       ${path} (${file} ada)"
        return 0
    fi

    if [ -d "${full}/.git" ]; then
        # repo sudah ada tapi isinya belum lengkap -> tarik update
        echo "danYAAP: update   ${path} (${branch})"
        local ulog
        ulog="$( cd "${full}" && git fetch -q origin "${branch}" 2>&1 && \
                 git checkout -q -B "${branch}" "origin/${branch}" 2>&1 )"
        if [ -e "${full}/${file}" ]; then
            echo "danYAAP: OK       ${path} (${file} ada)"
            return 0
        fi
        echo "danYAAP: GAGAL    update ${path}"
        printf '%s\n' "${ulog}" | grep -Ei 'fatal|error|denied|not found' | head -n 3 | sed 's/^/danYAAP:   /'
        return 1
    fi

    if [ -d "${full}" ] && [ -n "$(ls -A "${full}" 2>/dev/null)" ]; then
        echo "danYAAP: GAGAL    ${path} ada tapi bukan git repo (${file} hilang)"
        echo "danYAAP:   perbaiki manual: rm -rf ${path} && ./device/itel/S666LN/apply_changes.sh"
        return 1
    fi

    echo "danYAAP: cloning  ${path} (${branch})"
    local log
    log="$(cd "${_danyaap_top}" && mkdir -p "${path}" && rmdir "${path}" 2>/dev/null
           git clone -b "${branch}" "${url}" "${path}" 2>&1)"
    if [ -e "${full}/${file}" ]; then
        echo "danYAAP: OK       ${path} (${file} ada)"
        return 0
    fi
    echo "danYAAP: GAGAL    clone ${path}"
    printf '%s\n' "${log}" | grep -Ei 'fatal|error|denied|not found' | head -n 3 | sed 's/^/danYAAP:   /'
    return 1
}

_danyaap_need "device/itel/S666LN-kernel"        dtbo.img          sixteen       "https://github.com/KimelaZX/device_itel_S666LN-kernel"
_danyaap_need "device/millennium/common-kernel"  chihiro/Image.gz  seventeen     "https://github.com/MillenniumOSS/android_device_millennium_common-kernel"
_danyaap_need "vendor/itel/S666LN"               S666LN-vendor.mk  lineage-24.0  "https://github.com/TatankSutarman/vendor_itel_S666LN"
_danyaap_need "hardware/millennium"              Android.bp        seventeen     "https://github.com/MillenniumOSS/android_hardware_millennium"
_danyaap_need "vendor/mediatek/ims"              ims.mk            seventeen     "https://github.com/MillenniumOSS/android_vendor_mediatek_ims"

# Millennium common kernel: kalau clone normal gagal (misal LFS), coba tanpa
# blob LFS supaya kernel-headers tetap lengkap.
if [ ! -e "${_danyaap_top}/device/millennium/common-kernel/chihiro/Image.gz" ]; then
    echo "danYAAP: ulangi clone common-kernel tanpa filter LFS"
    ( cd "${_danyaap_top}/device" && rm -rf millennium/common-kernel
      git -c filter.lfs.smudge= -c filter.lfs.required=false \
          clone -b seventeen https://github.com/MillenniumOSS/android_device_millennium_common-kernel \
          millennium/common-kernel > /dev/null 2>&1 )
    [ -e "${_danyaap_top}/device/millennium/common-kernel/chihiro/Image.gz" ] && \
        echo "danYAAP: OK       device/millennium/common-kernel (chihiro/Image.gz ada)"
fi

# Ringkasan status: semua dependensi harus "ada".
for _danyaap_dep in \
    "device/itel/S666LN-kernel:dtbo.img" \
    "device/millennium/common-kernel:chihiro/Image.gz" \
    "vendor/itel/S666LN:S666LN-vendor.mk" \
    "hardware/millennium:Android.bp" \
    "vendor/mediatek/ims:ims.mk"; do
    _danyaap_path="${_danyaap_dep%%:*}"
    _danyaap_file="${_danyaap_dep#*:}"
    if [ ! -e "${_danyaap_top}/${_danyaap_path}/${_danyaap_file}" ]; then
        echo "danYAAP: PERINGATAN ${_danyaap_path} tidak lengkap (${_danyaap_file} hilang)"
        echo "danYAAP:   coba manual:"
        echo "danYAAP:   rm -rf ${_danyaap_path} && ./device/itel/S666LN/apply_changes.sh"
    fi
done

# Path milik manifest danYAAP (repo sync), hanya dilaporkan.
for _danyaap_dep in \
    "device/mediatek/sepolicy_vndr:SEPolicy.mk" \
    "hardware/mediatek:Android.bp"; do
    _danyaap_path="${_danyaap_dep%%:*}"
    _danyaap_file="${_danyaap_dep#*:}"
    [ -e "${_danyaap_top}/${_danyaap_path}/${_danyaap_file}" ] || \
        echo "danYAAP: PERINGATAN ${_danyaap_path} belum ada - jalankan repo sync"
done

# Helper build (tambahkan target ota supaya zip ROM benar-benar dibuat).
if [ -f "${_danyaap_top}/device/itel/S666LN/build.sh" ]; then
    . "${_danyaap_top}/device/itel/S666LN/build.sh"
fi

# ---------------------------------------------------------------------------
# Patch fenrir (LK yang di-patch) + WPA3: sekarang OTOMATIS tiap envsetup,
# seperti vendorsetup.sh.lineage, tapi apply_fenrir_patches.sh mencocokkan
# polanya dulu (system/core danYAAP adalah rebase A17, jadi posisi baris
# patch MillenniumOSS berbeda).
#
# Kalau device masih "dm-verity corrupt" / AVB merah setelah flash, cek
# "danYAAP: fenrir" di output envsetup: patch harus berstatus OK.
# ---------------------------------------------------------------------------
if [ "${DANYAAP_SKIP_FENRIR:-0}" != "1" ] && \
   [ -f "${_danyaap_top}/device/itel/S666LN/apply_fenrir_patches.sh" ]; then
    bash "${_danyaap_top}/device/itel/S666LN/apply_fenrir_patches.sh" | \
        sed 's/^/danYAAP: fenrir /'
fi

# Patch 0002 fastbootd butuh flag soong "fastbootd:bypass_lock_state",
# kalau tidak fastbootd akan tetap melaporkan status bootloader terkunci.
if [ "${DANYAAP_SKIP_FENRIR:-0}" != "1" ] && \
   grep -q 'FASTBOOT_BYPASS_LOCK_STATE' "${_danyaap_top}/system/core/fastboot/device/utility.cpp" 2>/dev/null && \
   ! grep -q 'bypass_lock_state' "${_danyaap_top}/device/itel/S666LN/BoardConfig.mk" 2>/dev/null; then
    printf '\n# fenrir: fastbootd selalu melaporkan unlocked (patch system/core 0002)\n$(call soong_config_set_bool,fastbootd,bypass_lock_state,true)\n' \
        >> "${_danyaap_top}/device/itel/S666LN/BoardConfig.mk"
    echo "danYAAP: fenrir fastbootd bypass_lock_state ditambahkan ke BoardConfig.mk"
fi

unset -f _danyaap_need 2>/dev/null
unset _danyaap_top _danyaap_audio_bp _danyaap_mill_vndk_bp
unset _danyaap_missing _danyaap_dep _danyaap_path _danyaap_file
