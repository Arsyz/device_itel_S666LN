# Device tree for the itel RS4 (S666LN)

## Android 17 QPR2 (cp4a): kernel 6.12

This branch targets Evolution X `cnb-q2`, based on `lineage-24.2`. Use
`lineage-24.0-beta2` for cp2a. It has not been built or booted yet.

```sh
repo init -u https://github.com/Evolution-X/manifest -b cnb-q2 --git-lfs
lunch lineage_S666LN-cp4a-userdebug
```

Compared with the `cnb` sources, the level 7 compatibility matrix is identical,
every platform file copied by `device.mk` still exists, and the new platform
SELinux types do not collide with this tree or `device/mediatek/sepolicy_vndr`.
The vendor and MediaTek dependencies use the same branches as cp2a.

This is an experimental bring-up. The device tree requires the **matching
S666LN kernel changes** (including the symlink repair and `panel_s666ln`).
Use Linux and a case-sensitive filesystem. Copying a Windows checkout can
turn kernel header symlinks into plain text.

From the ROM root, run `. build/envsetup.sh` in Bash. Look for
`S666LN: checking device dependencies`. If the ROM skips vendor setup
scripts, run `bash device/itel/S666LN/vendorsetup.sh` directly.
This clones missing vendor and hardware trees, preserves existing checkouts,
and syncs missing Kleaf projects using the ROM's 6.12 snippet and RS4 common
kernel. If `.repo/manifests/snippets/kernel-6.12.xml` is absent, setup uses
`tools/snippets/kernel-6.12.xml` from Evolution-X/manifest commit
`201768fd6815932e6cbbf401733359b3c0291e47` with its own AOSP remote.
The first setup can download several GB. Existing Git checkouts are
skipped. If the manual DT conflicts with roomservice or a stale repo project
list, automatic sync stops to protect the checkout. Resolve that conflict
before running any manual sync. The legacy external patches are opt-in:
review them before running `S666LN_APPLY_PATCHES=1 bash device/itel/S666LN/vendorsetup.sh`.

To retry setup and validate the kernel from the ROM root:

```sh
dt=device/itel/S666LN
common=kernel/platform/kernel-6.12/common
bash "$dt/vendorsetup.sh"
```

If the parent already provides the platform, setup uses `--existing-platform`
for a missing common checkout. Verify any existing common checkout yourself.
The prebuilt `device/itel/S666LN-kernel` tree is not used.

```sh
python3 "$dt/tools/check_kernel.py" "$common"
# After selecting lineage_S666LN-userdebug with the ROM's lunch release:
m bootimage vendorbootimage dtboimage vendor_dlkmimage
python3 "$dt/tools/check_kernel.py" "$common" --dist "$ANDROID_PRODUCT_OUT/obj/KERNEL_OBJ"
```

The source check compares module names, build inputs and panel compatibles.
The dist check additionally verifies output files. Neither tests hardware.
Keep the vendor tree on `lineage-24.0-beta` for the RS4 firmware.
The panel driver uses timings and DSI sequences from the local RS4 beta
ramdisk modules, with the selected panel determined by the DSI endpoint.
Test cold boot, display sleep/wake, brightness and 60/90/120 Hz on both
panel variants. `tran_touch` selects FT8057S or TD4160 from the active panel.
Android loads both controller modules from vendor_dlkm. Recovery loads them
after `spi_mt65xx` from vendor_boot. Keep `ft8057s_dpt_fw.bin` and
`td4160_lce_fw.img` in `/vendor/firmware` and the ramdisk's `/lib/firmware`.
Check touch input and suspend/resume after firmware download on both variants.
The HL7138 family and SC8548 drivers probe alternative charge pumps before
`mtk_tran_tc30`. Verify the actual chip ID, ADC readings and fault handling
on hardware. Fast charging and recovery touch remain unverified.

## Device specifications

| Basic                   | Spec                                                        |
| ----------------------- | :---------------------------------------------------------- |
| SoC                     | MediaTek Helio G99 Ultimate (6nm)                           |
| CPU                     | Octa-core (2x2.2 GHz Cortex-A76 & 6x2.0 GHz Cortex-A55)     |
| GPU                     | Mali-G57 MC2                                                |
| Memory                  | 8GB / 12GB                                                  |
| Shipped Android version | 13                                                          |
| Storage                 | 128GB / 256GB                                               |
| MicroSD                 | MicroSDXC                                                   |
| Battery                 | Non-removable Li-Po 5000 mAh                                |
| Dimensions              | 8.2 mm thickness                                            |
| Display                 | 720 x 1612 pixels, 20:9 ratio (~269 ppi density)            |
| Rear Camera 1           | 50 MP, f/1.6, (wide), AF                                    |
| Front Camera            | 8 MP                                                        |


## Device Picture

![itel RS4](https://fdn2.gsmarena.com/vv/pics/itel/itel-rs4-1.jpg)
