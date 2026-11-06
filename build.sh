#!/usr/bin/env bash
#
# Build helper for danYAAP. Run from the source root, after lunch.
#
# vendorsetup.sh is the original branch script and does not source this file,
# so load it yourself:
#
#   . device/itel/S666LN/build.sh
#   danyaap_build                 # build + OTA zip (default)
#   danyaap_build bootimage       # any other target
#
# What it does:
#   1. fixes the audio select() key before building (see below)
#   2. prepends "ota" when the first target is "yaap" (default), because
#      "mka yaap" alone produces no zip on this manifest.
#
# Note: "mka yaap" maps to "yaap: otapackage", but danYAAP overrides
# "otapackage" with a lighter target that does not install
# $(YAAP_TARGET_PACKAGE), so the zip is never produced without this.

function danyaap_build() {
    local top
    top="$(gettop 2>/dev/null)"
    if [ -z "${top}" ]; then
        echo "danyaap_build: run inside the source tree (source build/envsetup.sh + lunch)"
        return 1
    fi
    ( cd "${top}" || return 1

      local f

      # audio: hardware/interfaces uses the string key "true", but device.mk
      # sets the value with soong_config_set_bool, so Soong rejects the mix.
      f=hardware/interfaces/audio/common/all-versions/default/Android.bp
      if [ -f "${f}" ] && grep -q '^[[:space:]]*"true":.*SkipSpeakerLayoutChannelMaskField' "${f}"; then
          sed -i '/SkipSpeakerLayoutChannelMaskField/ s/^\([[:space:]]*\)"true":/\1true:/' "${f}"
          echo "danyaap_build: patched ${f}"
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
