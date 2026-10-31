#!/usr/bin/env bash
#
# Native build YAAP. Dijalankan dari root source tree (setelah lunch).
#
#   danyaap_build [make args...]
#
# Contoh:
#   danyaap_build                 # build + OTA zip (default)
#   danyaap_build yaap            # target sama, eksplisit
#   danyaap_build bootimage       # target lain tidak menyertakan cek zip
#
# Cara kerja:
#   1. rapikan hardware/millennium/vndk dan hardware/interfaces sebelum build
#   2. kalau target pertama adalah "yaap" (default), prepend "ota"
#      -> OTA package (zip ROM) ikut di-build tanpa mengubah repo override.
#
# Catatan: "mka yaap" memakai "yaap: otapackage", tapi di manifest danYAAP
# target "otapackage" sudah di-override (lebih ringan). Kalau override itu
# tidak memasang $(YAAP_TARGET_PACKAGE), zip ROM tidak pernah dibuat.

function danyaap_build() {
    local top
    top="$(gettop 2>/dev/null)"
    if [ -z "${top}" ]; then
        echo "danyaap_build: jalankan di dalam source tree (source build/envsetup.sh + lunch)"
        return 1
    fi
    ( cd "${top}" || return 1

      local f

      # audio: key select string -> bool (yaap/hardware_interfaces@seventeen)
      f=hardware/interfaces/audio/common/all-versions/default/Android.bp
      if [ -f "${f}" ] && grep -q '^[[:space:]]*"true":.*SkipSpeakerLayoutChannelMaskField' "${f}"; then
          sed -i '/SkipSpeakerLayoutChannelMaskField/ s/^\([[:space:]]*\)"true":/\1true:/' "${f}"
          echo "danyaap_build: patched ${f}"
      fi

      # libbinder-v32: dua definisi (hardware/millennium + hardware/lineage/compat)
      f=hardware/millennium/vndk/Android.bp
      if [ -f "${f}" ] && grep -q '^[[:space:]]*name: "libbinder-v32",' "${f}"; then
          sed -i 's/^\([[:space:]]*name: \)"libbinder-v32",/\1"libbinder-v32-millennium",/' "${f}"
          echo "danyaap_build: renamed duplicate libbinder-v32 in ${f}"
      fi

      local first="${1:-yaap}"
      local extra=()
      if [ "${first}" = "yaap" ] || [ "${first}" = "otapackage" ]; then
          extra=(ota)
      fi

      echo "danyaap_build: make -j$(nproc --all) ${extra[*]} $*"
      make -j"$(nproc --all)" "${extra[@]}" "$@"
    )
}
