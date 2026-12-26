# Device tree for the itel RS4 (S666LN)

## Android 17 QPR2 (cp4a): kernel 6.18

Work in progress. This branch starts from `lineage-24.2` and expects a staged
Linux 6.18 kernel in `device/itel/S666LN-kernel`. **No such kernel has been
built yet**, so `lunch` stops with an error. Use `lineage-24.2` for the working
6.12 kernel.

The 6.12 kernel is built inside the ROM tree. The MediaTek 6.18 modules need
their own Kleaf workspace, so here the kernel is built first and staged:

```sh
python3 device/itel/S666LN/tools/stage_kernel.py \
    --modules <modules dir> [<GKI modules dir>] \
    --image Image.gz --dtb mt6789.dtb --dtbo dtbo.img \
    --uapi kernel-uapi-headers.tar.gz --lists <load lists dir> \
    --out device/itel/S666LN-kernel
```

The script stops if a listed module or a dependency is missing, if modules come
from different builds, or if they are not built for 6.18. It never overwrites a
directory. `vendorsetup.sh` clones the staged kernel once it is published, and
leaves an existing kernel tree alone. The staging script was tested with the
6.12 modules only.

The kernel work is based on
[uvite64's S666LN port](https://github.com/uvite64/s666ln-kernel-manifest) of
the MediaTek 6.18 device modules.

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
