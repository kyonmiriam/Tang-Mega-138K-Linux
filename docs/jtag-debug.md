[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# JTAG debugging on AE350

This guide covers the two separate JTAG paths on the Sipeed Tang MEGA 138K
Pro AE350 setup, how to connect an external JTAG adapter to the AE350 debug
TAP, and how to use OpenOCD (and optionally GDB) for read-only CPU-state
inspection or an nSRST reset. It also lists what is currently validated
versus untested.

> **Scope:** The AE350 debug path is useful for read-only CPU-state
> inspection (halt, PC/CSR reads, resume) and nSRST reset. Broad GDB
> debugging features such as arbitrary register/memory writes, single-step,
> and hardware breakpoints are **not fully validated** on this AE350 Debug
> Module / OpenOCD combination; see [Known limitations](#known-limitations).

## Two JTAG paths, do not mix them up

| Path | Physical connector | What it reaches | Typical tools |
| --- | --- | --- | --- |
| **FPGA configuration JTAG** | Onboard USB-C port marked **JTAG\|UART** | FPGA configuration logic (bitstream/Flash A programming) and the PL diagnostic UART on P15 | GOWIN Programmer / GOWIN IDE (see the [hardware quick start](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/docs/quickstart.md)) |
| **AE350 CPU debug JTAG + nSRST** | 2x20 header pins (`TDI` P23, `TRST` P21, `TMS` W21, `TCK` Y21, `TDO` V16, `NSRST` U17; 3.3 V) | AE350 RISC-V Debug Module (CPU debug TAP) and the board nSRST reset input | OpenOCD + external FT2232H-class JTAG adapter, GDB |

The onboard USB-C port marked `JTAG|UART` is **not** the Linux CPU console
(CPU UART2 is on the 2x20 header `R23`/`T25`), and it is **not** the AE350
CPU debug TAP. For CPU JTAG debugging, wire an external FT2232H-class adapter
to the 2x20 header JTAG/nSRST pins.

All debugger I/O and FPGA banks on this board are **3.3 V**. Use a 3.3 V
adapter; do not connect a 5 V JTAG adapter. If multiple FTDI adapters are
attached, select the AE350 JTAG adapter explicitly with `adapter serial`
instead of opening an unrelated FTDI device (for example an FTDI
`Dual_RS232-HS` UART adapter).

## AE350 debug TAP identity

The AE350 Debug Module exposes one JTAG TAP and one RISC-V hart:

| Item | Value |
| --- | --- |
| JTAG TAP IDCODE | `0x1000563D` (mfg `0x31e` Andes Technology, part `0x0005`, ver `0x1`) |
| TAP IR length | `5` |
| Debug Module | RISC-V Debug Specification-style DM, `datacount=4`, `progbufsize=8` |
| Hart | hart 0, XLEN 32, `misa=0x4094312d` |
| System Bus Access (`sbcs`) | Not implemented (`0`) |
| Hardware trigger/breakpoint support | None reported (`trigger_count=0`) |

The CPU debug TAP is routed to the 2x20 header JTAG pins in the AE350 Linux
fabric, so no RTL rebuild is needed to attach to it.

## OpenOCD setup

OpenOCD and GDB are optional **external host tools**; they are not included
in this repository. OpenOCD is GPL-2.0+ software and GDB is GPL-3.0+; install
them from your distribution or from upstream. The configuration examples
below are original examples for this board; they do not redistribute OpenOCD
source or third-party config files.

### Install and verify OpenOCD

Install a package that includes the FTDI adapter driver and RISC-V target
support (OpenOCD **0.12.0** was used for validation). On Linux, your
distribution's `openocd` package is normally sufficient; see
<https://openocd.org/> for packages and source builds.

```bash
openocd --version
openocd -c 'adapter list' -c shutdown | grep -Ei 'ftdi|riscv'
```

`adapter list` should show `ftdi` (and the list of other compiled adapters).
The RISC-V target support is built into OpenOCD itself; no separate
`target/riscv` script is needed by the examples below because they use inline
`jtag newtap` and `target create` commands.

USB permissions are required to open the adapter. On Linux, ensure your user
can access the USB device (for example membership in the `plugdev` or
`dialout` group, or a suitable udev rule). Check the device with:

```bash
lsusb | grep -E '0403:6010'
```

An FT2232H dual-channel adapter normally enumerates with VID:PID
`0403:6010`. If more than one FTDI device is connected, find the adapter
serial with `lsusb -v -d 0403:6010` (or your udev/by-id rules) and uncomment
`adapter serial <serial>` in the configuration files.

### Read-only probe configuration

Save the following as `ae350-jtag.cfg`. This read-only probe profile defines
`nSRST` **without** output-enable, so it cannot accidentally drive a reset.

```tcl
# AE350 JTAG read-only probe profile (3.3 V FT2232H-class adapter).
adapter driver ftdi
ftdi vid_pid 0x0403 0x6010
ftdi channel 0
# adapter serial <YOUR-FT2232H-SERIAL>

ftdi layout_init 0x0088 0x008B
ftdi layout_signal nTRST -data 0x0010
# nSRST defined without output-enable: this profile never drives reset.
ftdi layout_signal nSRST -data 0x0020

transport select jtag
adapter speed 100

jtag newtap ae350 cpu -irlen 5 -expected-id 0x1000563D
target create ae350.cpu riscv -chain-position ae350.cpu
riscv set_command_timeout_sec 3

# Interactive GDB server uses the default port 3333. For headless scripts,
# add "gdb_port disabled" to the script/config to avoid port conflicts.
```

The FTDI layout masks are board-specific configuration values for the AE350
external FT2232H header connection; the syntax follows OpenOCD's FTDI driver
documentation. Start at the conservative **100 kHz** adapter speed used
during bring-up; raise it only after verifying stability.

### OpenOCD commands used in this guide

| Command | Purpose |
| --- | --- |
| `init` / `shutdown` | Initialize the adapter/target and exit cleanly |
| `targets` | List configured OpenOCD targets |
| `ae350.cpu curstate` | Read the target state (`running`, `halted`, ...) |
| `halt 5000` | Halt the hart with a 5000 ms timeout; issue once, do not retry blindly |
| `resume` | Resume a halted hart (always do this before exiting) |
| `reg pc` / `reg mstatus` / `reg mepc` / ... | Read a RISC-V register/CSR |
| `riscv dmi_read 0x11` | Read Debug Module `dmstatus` |
| `riscv dmi_read 0x16` | Read `abstractcs` (abstract command status) |
| `riscv dmi_read 0x38` | Read `sbcs` (System Bus Access status) |
| `riscv set_command_timeout_sec 3` | Bound each RISC-V command |
| `riscv set_mem_access abstract` | Select abstract memory access (no SBA on this DM) |
| `gdb_port disabled` | Disable the GDB server for headless/scripted probes |
| `adapter assert srst` / `adapter deassert srst` | Drive nSRST (reset config only, with `-oe`) |
| `mdw <addr> <count>` | Read words (only with abstract memory access; see limitations) |

### 1. Verify the TAP and examine the core

Use a bounded timeout so a missing adapter cannot leave OpenOCD hanging:

```bash
timeout 30 openocd -f ae350-jtag.cfg -c "init; targets; shutdown"
```

Expected lines include:

```text
Info : JTAG tap: ae350.cpu tap/device found: 0x1000563d (mfg: 0x31e (Andes Technology Corporation), part: 0x0005, ver: 0x1)
Info : datacount=4 progbufsize=8
Info : Examined RISC-V core; found 1 harts
Info :  hart 0: XLEN=32, misa=0x4094312d
```

`targets` should show the configured `ae350.cpu` RISC-V target. Some hosts
print a harmless
`libusb_get_string_descriptor_ascii() failed with LIBUSB_ERROR_INVALID_PARAM`
line with FTDI adapters; as long as the TAP lines and `init` succeed, it does
not affect JTAG operation.

### 2. Read-only CPU state inspection

Use a small probe script rather than leaving the core halted. Save this as
`ae350-probe.cfg` in the same directory:

```tcl
gdb_port disabled

init
echo "CPU_STATE_BEFORE=[ae350.cpu curstate]"
set halt_rc [catch {halt 5000} halt_result]
echo "HALT_RC=$halt_rc RESULT=$halt_result"
echo "CPU_STATE_AFTER_HALT=[ae350.cpu curstate]"

if {[ae350.cpu curstate] eq "halted"} {
    catch {reg pc}
    foreach r {mstatus mepc mcause mtval sstatus sepc scause stval satp} {
        catch {reg $r}
    }
    catch {riscv dmi_read 0x11}
    catch {resume}
    echo "CPU_STATE_FINAL=[ae350.cpu curstate]"
}
shutdown
```

Run with a bounded timeout:

```bash
timeout 30 openocd -f ae350-jtag.cfg -f ae350-probe.cfg
```

The verified read-only subset is:

- halt a running core (`halt 5000`);
- read `pc` and the transition CSRs (`mstatus`, `mepc`, `mcause`, `mtval`,
  `sstatus`, `sepc`, `scause`, `stval`, `satp`);
- read `dmstatus` with `riscv dmi_read 0x11`;
- resume the core and confirm it returns to `running`.

Always resume a halted core before exiting (`catch {resume}` above) so Linux
or U-Boot does not remain frozen after the debug session.

### 3. Debug Module register sanity checks

After a successful `init`, these DMI reads help confirm the debug transport:

| DMI register | Name | What to expect |
| --- | --- | --- |
| `0x11` | `dmstatus` | Version 2 DM, authenticated, hart halt/resume status bits; the halted/resume-ack bits change with core state |
| `0x16` | `abstractcs` | Reports `datacount=4`, `progbufsize=8`; `cmderr` should be 0 when idle |
| `0x38` | `sbcs` | `0` — no System Bus Access implemented on this DM |

The exact raw values of `dmstatus` vary with whether the hart is running,
halted, or resuming; do not hard-code a single value as a pass/fail check
unless you are also checking the state transition that produced it.

### 4. Memory access caveats

This AE350 Debug Module has **no System Bus Access** (`sbcs=0`). OpenOCD
memory access must therefore go through the RISC-V abstract command path:

```tcl
riscv set_mem_access abstract
```

Abstract memory reads (for example `mdw <address> <word-count>`) have been
used in narrow, controlled diagnostics, but broad memory access is not
validated across all core states and should be treated as a debug aid rather
than a guaranteed GDB memory interface. Never use JTAG for memory writes or
arbitrary bulk reads unless you have verified the exact operation for your
target image; use bounded command timeouts and always resume the core.

### 5. Issue an nSRST reset (optional)

`nSRST` is the board's global PS+PL reset input (active low). It resets the
AE350 CPU, peripherals and PL logic, but it does **not** reload or change the
FPGA bitstream; the current FPGA configuration is retained. The board reset
button (`USR_RST`) also feeds this reset path.

Only use a reset-capable configuration when you actually intend to reset the
board. Save as `ae350-reset.cfg`:

```tcl
gdb_port disabled

adapter driver ftdi
ftdi vid_pid 0x0403 0x6010
ftdi channel 0
# adapter serial <YOUR-FT2232H-SERIAL>

ftdi layout_init 0x0088 0x008B
ftdi layout_signal nTRST -data 0x0010
ftdi layout_signal nSRST -data 0x0020 -oe 0x0020
reset_config srst_only
transport select jtag
adapter speed 100

init
adapter assert srst
sleep 100
adapter deassert srst
shutdown
```

```bash
timeout 30 openocd -f ae350-reset.cfg
```

This asserts nSRST for about 100 ms and then releases it. Do not use JTAG
nSRST while another tool is programming Flash A, while the SD card is being
written, or while another OpenOCD process is using the same adapter. If the
board was holding a volatile SRAM-only bitstream, a reset keeps that fabric
configuration, but a power-cycle does not; for persistent boot use the flash
programming flow in the hardware repository.

## Interactive GDB session

OpenOCD includes a GDB server. The read-only base config above leaves the GDB
port at its default (`3333`); for scripted probes, `gdb_port disabled` avoids
port conflicts. Start OpenOCD interactively:

```bash
openocd -f ae350-jtag.cfg
```

In a second terminal, open a matching ELF (for example a built OpenSBI,
U-Boot or Linux `vmlinux` with debug symbols) and connect:

```bash
riscv32-linux-gdb /path/to/vmlinux
```

```gdb
(gdb) target extended-remote :3333
(gdb) monitor halt
(gdb) info registers pc
(gdb) monitor riscv dmi_read 0x11
(gdb) monitor resume
(gdb) detach
```

`monitor` forwards commands to OpenOCD. Because the AE350 DM does not
implement System Bus Access and broad GDB memory/step/breakpoint operations
are not fully validated, prefer explicit `monitor halt` / register reads /
`monitor resume` over automated GDB stepping or memory writes. If the core is
left halted or a GDB session fails, recover with `monitor resume`, or issue
one nSRST reset using the reset config above. The on-target `gdb` 15.2 in
the rootfs is a userspace debugger on the board, not a JTAG host debugger.

## OpenOCD troubleshooting

| Symptom | Things to check |
| --- | --- |
| No adapter found / `unable to find a matching FTDI device` | Check USB cable/port and `lsusb` (`0403:6010`); check user permissions/udev; verify `adapter serial` names the intended adapter |
| Permission denied opening the USB device | Add the user to the appropriate group or install a udev rule; log out/in after a group change |
| TAP not found, wrong ID, or `init` fails | Check the 2x20 header wiring (`TDI`/`TRST`/`TMS`/`TCK`/`TDO`), 3.3 V level, board power, and that you are not using the onboard USB-C configuration JTAG port; retry at 100 kHz |
| `halt` fails or target state is unexpected | Verify the AE350 fabric is loaded and `init` examined one hart; re-check TAP ID; if needed issue one nSRST reset and retry |
| Core appears frozen after a failed session | Re-open OpenOCD and `resume` the halted core, or issue one nSRST reset |
| GDB port 3333 already in use | Add `gdb_port disabled` for scripted probes or choose another port (for example `gdb_port 3334`) and connect to that port |
| `libusb_get_string_descriptor_ascii() failed ...` appears | Known harmless FTDI descriptor warning if `init` and TAP detection succeed |

Only one OpenOCD process should access the JTAG adapter at a time. Close
interactive OpenOCD sessions (`shutdown` or Ctrl-C) before running scripted
probes, and do not leave the hart halted.

## Known limitations

- **No System Bus Access (`sbcs=0`).** Memory access, if attempted, must use
  the RISC-V abstract probe path (`riscv set_mem_access abstract`) and is not
  as broadly validated as halt + PC/CSR reads. Do not assume arbitrary
  physical-memory access works.
- **No hardware triggers (`trigger_count=0`).** Hardware breakpoints are not
  available through this DM. Single-step was historically attempted and is
  not part of the validated read-only probe subset.
- **GPR/memory read reliability.** Halt + `pc` + transition CSRs + `dmstatus`
  + resume is the proven read-only path. Full GPR dumps and memory reads have
  shown abstract-command failures in some sessions; use a command timeout
  (`riscv set_command_timeout_sec 3`) and bounded process timeout, and never
  leave the hart halted.
- **CPU debug is separate from FPGA programming.** The onboard USB-C
  `JTAG|UART` configuration port and the 2x20 header AE350 debug JTAG are
  different paths. Programming the FPGA bitstream/Flash A is described in the
  hardware repository quick start; this document does not replace the
  bitstream programming flow.
- **nSRST is a reset, not a bitstream reload.** It does not substitute for
  programming a new bitstream and it is not a way to recover a corrupted
  Flash A configuration by itself.

## References

- [Tang MEGA 138K Pro AE350 hardware demo README](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/readme.md)
- [AE350 hardware quick start](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/docs/quickstart.md)
- [AE350 hardware overview: clocks, peripherals, LEDs and JTAG pins](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/docs/hardware.md)
- [Flash A layout, MultiBoot and SOFT_USB bridge](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/docs/flash-multiboot.md)
- [OpenOCD documentation](https://openocd.org/doc/html/)
- [OpenOCD FTDI adapter documentation](https://openocd.org/doc/html/Debug-Adapter-Configuration.html#FTDI)
- [RISC-V Debug Specification](https://riscv.org/technical/specifications/)

See also [quickstart.md](quickstart.md), [boot-chain.md](boot-chain.md) and
[uboot.md](uboot.md) for the normal Linux boot and console flow.
