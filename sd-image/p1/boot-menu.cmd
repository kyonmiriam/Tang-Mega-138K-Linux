# AE350 SD boot menu (C1 U-Boot 2026.10 with CONFIG_CMD_BOOTMENU).
#
# The full EFI Linux flow is kept separately in linux.scr so that the menu
# cannot accidentally bypass the Image/DTB/WS2812/fail-closed gates.
#
# Default after the bootmenu timeout is Linux. The Memory test entry asks
# for a start/end range; empty input keeps the 16 MiB default.
# U-Boot 2026.10 names the command `mtest` (not `memtest`).
# The C1 mtest guard allows only 0x10000000..0x3E000000, aligned, end
# exclusive, and below the relocated U-Boot.

setenv bootmenu_default 0
setenv bootmenu_delay 5
setenv bootmenu_0 'Linux boot=fatload mmc 0:1 0x02800000 linux.scr && test 0x${filesize} -eq 0x17AC && source 0x02800000'
setenv bootmenu_1 'Memory test (custom range)=run mtest_prompt'
setenv mtest_prompt 'echo "Memory test: empty input keeps 16 MiB default (0x10000000..0x11000000)"; setenv mtest_start 0x10000000; setenv mtest_end 0x11000000; askenv mtest_start "Start address (hex, default 0x10000000):"; if test -z "${mtest_start}"; then setenv mtest_start 0x10000000; fi; askenv mtest_end "End address exclusive (hex, default 0x11000000):"; if test -z "${mtest_end}"; then setenv mtest_end 0x11000000; fi; mtest ${mtest_start} ${mtest_end} 0 1'
bootmenu
