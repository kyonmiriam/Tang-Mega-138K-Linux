# AE350 SD boot script (GPT EFI release, R119 Image, 8RX/2TX).
#
# Compiled with `mkimage -A riscv -O linux -T script -C none` (or the
# deterministic mkbootscr.py fallback) and loaded from FAT p1 by the C1
# U-Boot. This script is the SD release path, not the TFTP recovery path.
#
# Chain (external-DTB route):
#   kernel Image 0x10000000 -> initrd 0x08000000 -> DTB 0x02600000 -> bootefi
# The kernel is built with CONFIG_BUILTIN_DTB=n and CONFIG_EFI_STUB=y, so the
# external DTB passed to bootefi governs Linux. No fw_jump or shim is used:
# C1's FIT-resident OpenSBI remains active. Plain `fdt addr` is intentional;
# it leaves gd->fdt_blob as U-Boot's control DTB so bootefi can inject its
# OpenSBI reserved-memory node into the external DTB.
#
# DTB fallback chain (first valid wins; each tier validated with `fdt addr`):
#   1. ${dtb_name}        (default ae350.dtb at FAT root)
#   2. ${dtb_fallback}    (default fallback/ae350-fallback.dtb, pristine SD copy)
#   3. flash PS tail      (Flash B 0x00E00000, 16 KiB read window; sf probe 0:1)
# All three invalid -> fail closed (no bootefi).
#
# boot.env (optional, same FAT partition): text env imported via
# `env import -t`; it may override only bootargs. The path/address/size
# variables are re-asserted below, and card_bootcmd is not supported on this
# release script. The shipped release boot.env is fully commented; the
# verifier pins it by hash.
#
# Root device numbering: p2 is the GPT ext4 rootfs; ESP is p1. It is
# /dev/mmcblk0p2. Keep GPT p1/p2 geometry; MBR p5 numbering is not used.
# Historical MBR p5 references are obsolete.
#
# EFI release pins: Image size 0x1435C00 and the bootefi image:size:initrd:size:FDT form.
# The size is saved immediately after fatload Image because later fatloads
# overwrite U-Boot's ${filesize}.

echo "AE350 SD EFI boot: mmc 0:1"
setenv loadaddr 0x00100000
setenv kern_addr 0x10000000
setenv kern_bytes 0x1435C00
setenv fdt_addr 0x02600000
setenv initrd_addr 0x08000000
setenv initrd_name initrd.gz
setenv initrd_bytes 0x21B
setenv overlay_addr 0x03100000
setenv envfile_addr 0x02a00000
setenv dtb_name ae350.dtb
setenv dtb_fallback fallback/ae350-fallback.dtb
setenv dtb_flash_off 0x00E00000
setenv bootargs_default 'console=ttyS0,115200 earlycon rdinit=/init'
setenv bootargs "${bootargs_default}"

if fatload mmc 0:1 ${envfile_addr} boot.env; then
    echo "boot.env loaded"
    if test 0x${filesize} -gt 0x1000; then
        echo "FAIL: boot.env exceeds 4 KiB"
        exit
    fi
    if env import -t ${envfile_addr} ${filesize}; then
        echo "boot.env imported"
    else
        echo "FAIL: boot.env import failed"
        exit
    fi
fi

# Re-assert every path/address/size after env import. boot.env may override
# bootargs only; it cannot redirect the kernel, DTB, overlay, or scratch
# addresses, and card_bootcmd is no longer a bypass in this script.
setenv loadaddr 0x00100000
setenv kern_addr 0x10000000
setenv kern_bytes 0x1435C00
setenv fdt_addr 0x02600000
setenv initrd_addr 0x08000000
setenv initrd_name initrd.gz
setenv initrd_bytes 0x21B
setenv overlay_addr 0x03100000
setenv envfile_addr 0x02a00000
setenv dtb_name ae350.dtb
setenv dtb_fallback fallback/ae350-fallback.dtb
setenv dtb_flash_off 0x00E00000
setenv bootargs_default 'console=ttyS0,115200 earlycon rdinit=/init'
if test -z "${bootargs}"; then
    setenv bootargs "${bootargs_default}"
fi

if fatload mmc 0:1 ${kern_addr} Image; then
    setenv kern_size ${filesize}
    echo "Image loaded to ${kern_addr} (${kern_size} bytes)"
else
    echo "FAIL: Image not loaded"
    exit
fi

if test 0x${kern_size} -ne ${kern_bytes}; then
    echo "FAIL: Image size 0x${kern_size} != ${kern_bytes}"
    exit
fi

if fatload mmc 0:1 ${initrd_addr} ${initrd_name}; then
    setenv initrd_size ${filesize}
    echo "initrd loaded to ${initrd_addr} (${initrd_size} bytes)"
else
    echo "FAIL: initrd not loaded"
    exit
fi
if test 0x${initrd_size} -ne ${initrd_bytes}; then
    echo "FAIL: initrd size 0x${initrd_size} != ${initrd_bytes}"
    exit
fi

if fatload mmc 0:1 ${fdt_addr} ${dtb_name} && fdt addr ${fdt_addr}; then
    echo "DTB: primary ${dtb_name}"
elif fatload mmc 0:1 ${fdt_addr} ${dtb_fallback} && fdt addr ${fdt_addr}; then
    echo "FALLBACK DTB active (SD ${dtb_fallback})"
elif sf probe 0:1 && sf read ${fdt_addr} ${dtb_flash_off} 0x4000 && fdt addr ${fdt_addr}; then
    echo "FALLBACK DTB active (flash ${dtb_flash_off})"
else
    echo "FAIL: no valid DTB (primary, SD fallback, flash fallback)"
    exit
fi
if fdt resize 0x4000; then
    echo "fdt resize OK"
else
    echo "FAIL: fdt resize"
    exit
fi
if fatload mmc 0:1 ${overlay_addr} overlays/ae350-overlay.dtbo; then
    if fdt apply ${overlay_addr}; then
        echo "overlay applied"
    else
        echo "FAIL: overlay apply"
        exit
    fi
else
    echo "INFO: no overlays/ae350-overlay.dtbo"
fi

if fdt set /chosen bootargs "${bootargs}"; then
    echo "bootargs set"
else
    echo "FAIL: fdt set /chosen bootargs"
    exit
fi

# Every accepted DTB (primary, SD/flash fallback, or overlay) must keep the
# official WS2812 path enabled and the retired PL path disabled.
if fdt get value ws_atc /soc/spi@f0f00000/ws2812b@0 status         && test "${ws_atc}" = "okay"; then
    echo "WS2812 gate: atcspi200 okay"
else
    echo "FAIL: WS2812 atcspi200 status is not okay"
    exit
fi
if fdt get value ws_pl /soc/spi@f8002000/ws2812b@0 status         && test "${ws_pl}" = "disabled"; then
    echo "WS2812 gate: PL disabled"
else
    echo "FAIL: PL WS2812 status is not disabled"
    exit
fi

if fdt get value rxv_status /soc/mmc@f8002000 status && test "${rxv_status}" = "disabled"; then
    echo "RXV gate: disabled"
else
    echo "FAIL: DTB is not the RXV-disabled DTB"
    exit
fi

echo "EFI boot: bootefi ${kern_addr}:0x${kern_size} ${initrd_addr}:0x${initrd_size} ${fdt_addr}"
bootefi ${kern_addr}:0x${kern_size} ${initrd_addr}:0x${initrd_size} ${fdt_addr}
echo "FAIL: bootefi returned without entering Linux"
exit
