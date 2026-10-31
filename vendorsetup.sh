# Shebang intentionally missing - do not run as a script
#
# danYAAP build:
#   Every S666LN dependency is now pulled by repo through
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
