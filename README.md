# Device tree for the itel RS4 (S666LN)

## Android 16 (bp4a) with kernel 6.12

Based on `lineage-23.2-rebase3`. Only the kernel integration differs: Kleaf
builds the kernel, DTB, DTBO and modules from
`Arsyz/android_kernel_itel_S666LN-6.12` (`android16-6.12-common`). The
`S666LN-kernel` and `common-kernel` prebuilts are not used. This branch has
not been built or booted yet.

From the ROM root, on Linux and a case-sensitive filesystem:

```sh
. build/envsetup.sh   # clones missing dependencies and syncs the kernel platform
python3 device/itel/S666LN/tools/check_kernel.py
lunch lineage_S666LN-bp4a-userdebug
m bootimage vendorbootimage dtboimage vendor_dlkmimage
```

Existing checkouts are kept, so make sure they use the branches listed in
`vendorsetup.sh`. The first setup downloads several GB. Set
`S666LN_BOOT_DEBUG=1` for debuggable userdebug test builds.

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