# Device tree for the itel RS4 (S666LN)

## Android 17 QPR2 (cp4a): kernel 6.18

Work in progress. **Kernel 6.18 builds, but it has never been booted on a
phone.** Use `lineage-24.2` for the working 6.12 kernel.

This branch uses a finished kernel in `device/itel/S666LN-kernel`, which
`vendorsetup.sh` clones from
[device_itel_S666LN-kernel-prebuilt](https://github.com/Arsyz/device_itel_S666LN-kernel-prebuilt/tree/lineage-24.0-6.18).
The source is the `android17-6.18` branch of
[android_kernel_itel_S666LN-6.12](https://github.com/Arsyz/android_kernel_itel_S666LN-6.12/tree/android17-6.18).
A clean clone of that
repository follows the published kernel on every `. build/envsetup.sh`, also
when you switch between the 6.12 and 6.18 branches. Local changes and other
trees are left alone. The repository is private, so log in to GitHub first.
To stage your own build instead:

```sh
python3 device/itel/S666LN/tools/stage_kernel.py \
    --modules <modules dir> [<GKI modules dir>] \
    --image Image.gz --dtb mt6789.dtb --dtbo dtbo.img \
    --uapi kernel-uapi-headers.tar.gz --lists <load lists dir> \
    --out device/itel/S666LN-kernel
```

The script stops if a listed module or a dependency is missing, if modules come
from different builds, or if they are not built for 6.18. It never overwrites a
directory.

The modules are our 6.12 modules ported to 6.18.
[uvite64's S666LN port](https://github.com/uvite64/s666ln-kernel-manifest) of
the MediaTek 6.18 device modules served as a reference.

Keep the vendor tree on `lineage-24.0-beta` for the RS4 firmware.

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
