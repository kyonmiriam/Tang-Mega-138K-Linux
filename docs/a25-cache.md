[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# GOWIN A25 cache and atomic quirks: a standalone survival guide

The AndesCore **A25** inside the GOWIN AE350 is generally a friendly 32-bit
RISC-V core. Like many friendly things, it has a couple of strong opinions:
its LR/SC atomic path really likes a warm cache line, and its L1 data cache
does not believe in sharing with DMA masters. This document is the full
story of those opinions, what this repository does about them, and one
clearly-labeled campfire theory about why Andes' own validation platform does
not seem to run into the same trouble.

If you only remember one thing: **use the kernel, firmware, toolchain and
rootfs together as shipped here, and do not sprinkle raw A-extension atomics
on top like confetti.** Generic binaries or generic cache-coherency
assumptions can hang, corrupt data, or fail to boot. 🐢

This is the standalone deep-dive linked from the README; the short version
is in the README's "Key limitations at a glance" section.

## The 30-second version

- The A25 advertises the RISC-V **A** extension in `misa`. The A extension is
  a bit like a sticker on a box: the interesting question is what happens
  when you take it out on a cold cache line.
- On this AE350 integration, `lr.w`/`sc.w` and AMO operations on a cold or
  evicted cache line may fail to make forward progress; the established
  workaround is to **prime** the cache line (`lw` + `fence r,rw`) before the
  atomic operation.
- On top of that, `lr.w` has been observed returning the **wrong prior
  value** in a compare-exchange sequence. A plain load immediately before
  the atomic can read the expected value correctly while `lr.w` returns
  something else. The preload helps progress; it does not fix `lr.w`'s
  return value.
- The shipped stack therefore avoids relying on hardware LR/SC/AMO in
  ordinary code: the kernel uses generic uniprocessor atomics, userland
  defaults to a **no-A** target, musl's `a_cas` uses a primed LR/SC sequence,
  and OpenSBI uses an ordered load-compare-store on this single-hart
  platform.
- **No public GOWIN (or Andes) formal explanation/errata for this behavior
  is known to us at the time of writing.** The "why doesn't Andes see it?"
  section below is **pure speculation** and is labeled accordingly. 🧂

## Hardware background

The AE350 hard core is an AndesCore **A25** (AndeStar V5, RV32IMAFDC) with:

- 32 KiB L1 instruction cache and 32 KiB L1 data cache, 4-way, 32-byte cache
  lines.
- A **single hart** in this AE350 integration.
- L1-only cache documented by the GOWIN AE350 manuals. Some optional L2
  cache code paths exist behind kernel options, but L2 presence, mode and
  propagation on this target are unproven and **L2 is disabled** in this
  repository. Treat the L2 configuration options as a "do not press this
  button without a hardware qualification" button.

Cache control uses Andes custom CSRs: `MCACHE_CTL` (CSR `0x7ca`) and the
`CCTL` command/address CSRs (`0x7cb`/`0x7cc` in M-mode, `0x80b`/`0x80c` in
S/U-mode). The M-mode U-Boot SPL enables the L1 caches and sets
`MCACHE_CTL.CCTL_SUEN` (bit 8), which allows supervisor-mode CCTL accesses;
OpenSBI also initializes the caches early and disables branch-prediction
stalls before entering S-mode. Firmware must keep `CCTL_SUEN` enabled when
using the kernel cache-maintenance backend, otherwise S-mode CCTL accesses
trap.

## Issue 1: LR/SC and AMO need a primed cache line

The A25's atomic path is cache-residency based. On a cold or evicted cache
line, a plain `lr.w`/`sc.w` or AMO sequence can fail to make forward progress
and can behave like a livelock/hang. In addition, on this AE350 integration
`lr.w` is not a reliable source of the prior value in a compare-exchange
sequence: hardware tests have observed a plain load reading the expected
value immediately before the atomic sequence while the `lr.w` sequence
reported a different prior value. This affects not only user code but also
firmware using `atomic_cmpxchg()`.

In other words: the A extension is present in `misa`, but it apparently did
not receive the memo about cold cache lines. A few extra details from the
bring-up trenches:

- The failure is not just "a little slow". A `sc.w` retry loop can spin
  forever waiting for a reservation that never succeeds; a cold AMO can sit
  there like a parked car.
- The vendor-style workaround is to **prime the cache line** immediately
  before the atomic operation:

  ```asm
  lw        zero, (address)   # load the target line into L1 D-cache
  fence     r, rw             # order the load before the atomic
  lr.w.aqrl old, (address)    # atomic sequence follows
  ...
  sc.w.aqrl status, new, (address)
  ```

- Priming helps the atomic sequence make forward progress. It does **not**
  magically repair `lr.w`'s returned prior value: the vendor-style
  `lw zero` + `fence r,rw` preload has been measured alongside a case where
  `lr.w` still returned the wrong value, so a compare-exchange that compares
  against `lr.w`'s result can still fail. (And while you are listing
  suspects: a vendor adaptation once also managed to overwrite the matched
  prior value with the `sc.w` status on the way out, which is a great way
  to never return the right answer.)
- For compare-exchange specifically, the OpenSBI AE350 port does not use
  `lr.w`/`sc.w` at all. On a single hart it uses an ordered plain
  load-compare-store:

  ```asm
  fence   rw, rw
  lw      prior, 0(address)
  bne     prior, expected, 1f
  sw      desired, 0(address)
  1: fence rw, rw
  ```

  That is correct only because this platform boots **one hart**. Two harts
  could both observe the old value and both store; it is not a general
  multi-hart atomic primitive. (Single-hart is doing a lot of heavy lifting
  in this paragraph.)

- Public measurements on sibling Gowin AE350 setups (for example the
  Linux-on-LiteX-VexRiscv PR #463 work) report a similar cold-versus-primed
  profile, with preloaded LR/SC and AMO passing once the cache/init envelope
  is right. The moral is subtle: "A25 atomics are broken" is too blunt;
  "A25 atomics are very picky about cache state, initialization and
  integration" is closer to the truth. Do not turn a cache-lazy test into a
  silicon indictment.

### What this repository does

| Layer | Approach |
| --- | --- |
| OpenSBI | Preloads `lw zero; fence r, rw` before `amoadd`/`amoswap`/LR/SC sequences in its atomic helpers and spinlocks; uses the single-hart ordered load-compare-store for `atomic_cmpxchg`; initializes L1 caches before the boot lottery. |
| Linux kernel | `CONFIG_RISCV_GOWIN_AE350` (32-bit, `!SMP`) selects generic uniprocessor atomics/bitops/cmpxchg/futex instead of hardware LR/SC/AMO instructions. |
| Userland toolchain | Target ISA is `rv32imfdc_zicsr_zifencei` (**no A extension** by default); libgcc/libstdc++/on-target gcc are built no-A. |
| musl | `0001-riscv32-prime-ae350-lrsc.patch` makes `a_cas` do a primed load + `fence r,rw` before `lr.w`/`sc.w`, enabling the A extension only around that sequence. |
| libatomic / packages | libatomic's RV32 path is forced to its POSIX-lock/plain-load-store fallbacks; `ae350-sync` provides a primed `__sync_*`/`__atomic_*` shim for packages that need it (for example fio and p7zip). |
| musl software-CAS variant | **Not shipped. Do not select it.** This tree uses the primed-LR/SC path only. |

The relevant sources are:

- `linux/patches/0001-gowin-ae350-linux-6.14.5.patch` (kernel config/atomics,
  page-table `sfence.vma`, A25 CCTL backend)
- `opensbi/patches/0001-gowin-ae350-platform.patch` (cache init and primed
  atomic helpers)
- `buildroot/external/ae350-ilp32d/patches/musl/0001-riscv32-prime-ae350-lrsc.patch`
- `buildroot/external/ae350-ilp32d/patches/gcc/` (libatomic fallbacks)
- `buildroot/external/ae350-packages/package/ae350-sync/`

## Two workaround routes, and why this project picked the primed one

Once you accept that the A25's atomic path is "special", there are two
classic ways to get on with your day. They are not equally brave.

### Route A: primed LR/SC (the one we ship)

Prime the cache line immediately before each attempt, then let the hardware
do a normal `lr.w`/`sc.w` retry loop:

```asm
lw        zero, (address)     # warm up the cache line (the "please" step)
fence     r, rw               # order the load before the atomic
lr.w.aqrl old, (address)
...
sc.w.aqrl status, new, (address)
```

The musl `a_cas` patch wraps exactly the three-instruction sequence in
`.option push` / `.option arch,+a` / `.option pop`, so the rest of the
userland remains a polite no-A `rv32imfdc` target. The companion
`ae350-sync` shim uses the same primed sequence for packages that ask for
`__sync_*`/`__atomic_*` operations.

**Good news:**

- It still uses a real hardware LR/SC reservation for the actual
  load-compare-store, so acquire/release ordering and the retry-on-failure
  contract survive. That matters in preemptible Linux userland: pthread
  mutexes, `fork()`, signals and C11 atomics are not held together by
  optimism alone.
- It is the path that has been hardware-validated: the S-mode + Sv32
  envelope test passed 64/64 primed attempts, and the shipped primed musl
  rootfs is the verified board userland baseline. Public sibling Gowin AE350
  measurements (Linux-on-LiteX-VexRiscv PR #463) use the same primed-LR/SC
  patch.
- The no-A toolchain footprint stays small: only the audited `a_cas`/shim
  sites opt into the A extension; arbitrary user code still compiles without
  hardware atomics.
- The patch is ABI-independent (works for ilp32 and ilp32d), so it does not
  fight the hard-float ilp32d toolchain.

**Bad news (the fine print):**

- You must remember to prime **every** retry; a bare LR/SC site that bypasses
  the patch can still run into the cold-line problem. The patch keeps the
  retry inside the primed loop for a reason.
- It is still a single-hart solution. No SMP, no cross-hart atomicity, and
  no promise that raw A-extension assembly pasted into your own code will
  behave.
- `lr.w`'s returned prior value is still suspect on this integration, so
  compare-exchange uses the ordered plain load-compare-store path (see
  Route B) instead of trusting `lr.w`'s answer.

### Route B: software CAS / ordered plain load-compare-store (the tempting shortcut)

If hardware atomics are this moody, why not skip them altogether? Replace
`a_cas` with an ordered plain load-compare-store (or disable A everywhere and
use generic UP atomics / POSIX mutexes):

```asm
fence   rw, rw
lw      prior, 0(address)
bne     prior, expected, 1f
sw      desired, 0(address)
1: fence rw, rw
```

No cache priming, no `lr.w`, no `sc.w`, no A extension — what's not to
like? Well, the tiny detail called **atomicity**. This sequence is only
atomic if nothing can run between the `lw` and the `sw`: no interrupt
handler touching the same word, no preempted thread, no signal handler, no
second hart (and on this project there is only one hart anyway). A single
hart is not the same as "nothing else runs concurrently" in Linux userland.
If a context switch happens after the load and another thread updates the
variable, the compare still succeeds on stale data and the store quietly
loses an update. Software CAS is great for a bare-metal single-threaded
world (and for an early M-mode firmware path or interrupt-disabled kernel
primitive); for general preemptible userland `a_cas`, it is a clever way to
turn a hang bug into a data-corruption bug. 🎭

**Where the project still uses Route-B-style logic (safely):**

- The Linux kernel's `CONFIG_RISCV_GOWIN_AE350` selects generic
  uniprocessor atomics that rely on interrupt/preemption protection; that is
  a kernel-level contract, not a userland `a_cas` drop-in.
- libatomic is patched to its POSIX-lock/plain-load-store fallback; its lock
  itself is protected by musl's primed `a_cas`.
- OpenSBI's single-hart `atomic_cmpxchg` uses the ordered load-compare-store
  during early single-hart boot; the AE350 boot path has one hart and does
  not pretend this is a general multi-hart atomic primitive.
- The musl **software-CAS variant** (ordered plain load-compare-store inside
  `a_cas`) is **not shipped and must not be selected** in this repository;
  the project policy bans it without explicit owner consent. We keep it in
  the "do not do this in userland" drawer with a warning label.

### So why did we choose Route A for `a_cas`?

Because Route A keeps real hardware reservation semantics while confining
the A-extension weirdness to a tiny, audited, primed sequence. It is the
route that has been tested in S-mode with the MMU on (64/64), it matches the
public LiteX PR #463 workaround, it supports the full C/C++/GDB/on-target
toolchain and the ilp32d ABI, and it does not ask userland threads to behave
like a cooperative bare-metal loop. Route B is simpler and tempting, but it
trades a cache-priming annoyance for a correctness hole in preemptible
userland; the project explicitly rejected that trade for musl `a_cas` (and
keeps ordered load-compare-store only where the single-hart, non-preemptible
contract actually holds). One is a quirky hardware contract with a known
workaround; the other is a time bomb with a nice code diff. We picked the
former. 🐢

### Limitations of the atomic workaround

- **Single-hart only.** No SMP support and no cross-hart atomicity guarantee.
- **Not every atomic instruction is safe.** `lr.w`/`sc.w`/AMO instructions
  used directly (raw inline assembly, an unpatched libc/compiler runtime, or
  a prebuilt binary built with the A extension) bypass the priming rule and
  may hang or return wrong results. The packaged rootfs and on-target
  compiler are built to avoid that; statically link or rebuild custom
  packages with the shipped toolchain and primed helpers.
- **Compare-exchange must not trust `lr.w`'s return value** on this core;
  use the ordered load/store sequence on single-hart, or an existing primed
  implementation from this tree.
- **Atomic operations are slower.** Software locks/primed sequences trade
  performance for correctness; heavy atomic contention is not a target use
  case. The A extension is not a free speed upgrade here.
- **No software-CAS musl substitution.** The primed-LR/SC musl patch is the
  only supported userland baseline in this repository.

## Why doesn't Andes' validation platform see it? (Pure speculation section)

> **⚠️ Important:** The following is **speculation and folklore**, not a
> statement from GOWIN or Andes. We have no access to internal validation
> material, and **GOWIN has not published a formal explanation or erratum for
> this behavior to our knowledge (as of the time of writing)** — nor have we
> found an official Andes statement describing it. Take the ideas below with
> a large grain of salt 🧂 and do not cite them as fact.

The obvious question is: if Andes validated the A25 with the A extension and
cache, why does the GOWIN AE350 implementation behave this way while Andes'
own validation platform apparently does not? Nobody has handed us the answer
under NDA (or otherwise), but here are the favorite guesses from debugging
sessions — ranked by how often they are mumbled over coffee, not by proof:

1. **The "single-core trim didn't re-check the cache/reservation contract"
   guess.** GOWIN's AE350 integration is a single-hart, customized
   configuration: one A25 core, customized data memory, an FPGA AHB-to-DDR3
   bridge and GOWIN's generated wrapper. Andes' publicly visible reference
   target (for example the `ae350-a25mp` configuration in its BSP) is a
   multi-core A25MP-style platform that assumes normal hardware atomics.
   The guess is that when the design was trimmed down to a single-core
   integration, some cache/reservation/coherency contract that the core's
   atomic path quietly relies on (cache-line residency, the local
   reservation monitor, cacheability attributes, or how the core expects a
   reservation to behave on a cache miss) was not adjusted or revalidated
   with the same rigor as on the multi-core validation platform. In other
   words: the core may be fine, but the cache contract may have ended up
   with its shoelaces tied together during integration. The customized data
   port exposes no visible exclusive/lock/reservation sideband, so the
   atomic story lives or dies on the cache behavior inside the hard core —
   a suspicious place for an integration difference to hide.

2. **The "validation environment has a nicer cache life" guess.** Andes'
   validation platform may run with its own memory subsystem, standard
   cache initialization sequence and cacheable memory attributes, where
   atomics are exercised on warm cache lines after full initialization.
   GOWIN AE350 adds a customized AHB-to-DDR3 bridge, FPGA fabric, different
   reset/clocking topology and possibly different cache-initialization
   expectations. Our own measurements show that cache initialization +
   priming changes the outcome (cold-uninitialized fails; full
   init + preload can pass on this very fabric), which is consistent with
   an environment/procedure difference exposing behavior that Andes'
   validation setup never visited — rather than a magical Gowin-only
   transistor curse.

3. **The "coverage and documentation gap" guess.** The A25 documentation and
   demos mention the A extension and AMO operations; GOWIN's manuals are not
   a detailed atomic cache-miss characterization, and there is no public
   errata document we could find. Maybe the validation suite tested the
   happy path (cached, warm, linear code) and did not chase a compare-exchange
   across a cold/evicted line in a Linux-like lock loop; maybe an integration
   assumption was simply never part of the test matrix. The existence of
   vendor-style `lw zero` + `fence r,rw` preload workarounds in GOWIN-side
   community/software trees hints that somebody noticed something was
   finicky, but it is not a formal root-cause statement.

A few things that are **not** guesses (and are worth repeating):

- The failure is **measured on this platform**; it is reproducible and it
  matters for real software (glibc/static binaries with bare LR/SC in early
  libc locks have livelocked here; kernel/userland workarounds are
  deliberate).
- Public sibling Gowin AE350 setups report the same
  cold-vs-primed flavor, but at least one public setup can pass preloaded
  LR/SC once cache initialization + preload are in place. So this is better
  described as **measured platform/integration behavior with cache-state
  dependence**, not "every A25 ever made is broken".
- If you are from GOWIN or Andes and have the real explanation, please open
  an issue or send a note. We will happily replace this entire section with
  an "official answer" paragraph — and we promise to keep it only slightly
  less funny. Until then, our crystal ball remains in the shop.

## Issue 2: non-coherent L1 data cache

The second quirk: the A25 does **not** implement Zicbom cache-block
operations, and its L1 data cache is not hardware-coherent with AHB masters
such as the SD DMA, Ethernet or other bus masters. Think of the L1 cache as
a private diary: DMA writes to memory do not automatically update the diary,
and the page-table walker does not read the diary either. In addition, the
page-table walker does not snoop L1 data-cache stores, so a page-table
update written through the cache may not be visible to the walker without
maintenance.

### What this repository does

- The kernel enables the Andes A25 CCTL backend:
  `CONFIG_ERRATA_ANDES_A25_CMO=y`, `CONFIG_RISCV_DMA_NONCOHERENT=y`,
  `CONFIG_RISCV_NONSTANDARD_CACHE_OPS=y`, with
  `CONFIG_ERRATA_ANDES_A25_L2_OFF=y`. The backend registers L1 D-cache
  clean/invalidate/writeback-invalidate operations over the custom
  `ucctlbeginaddr` / `ucctlcommand` CSRs, using 32-byte cache lines, for
  the RISC-V DMA API.
- The device tree marks DMA devices with `dma-noncoherent` where needed
  (for example the LiteSDCard host) so the DMA API performs cache
  maintenance around transfers.
- Page-table writes are followed by `sfence.vma` on this platform (see
  `set_pte()`/`set_pmd()` in the kernel patch) to synchronize the
  non-snooping walker.
- The U-Boot LiteSD hard-DMA path also flushes/invalidates D-cache around
  DMA buffers. Its buffer comment warns that a buffer must not share a
  cache line with unrelated data because maintenance operates on whole
  32-byte lines.
- L2 is disabled in the DTB (`dtb_l2off_require.py` gate enforces the
  L1-only view) and the optional L2 maintenance code paths are off. The
  config gates exist only as latent options for future validated hardware
  work; do not turn them on without measuring the exact target. There is
  no L2 on this target as far as GOWIN's documentation is concerned; the
  L2 knobs are more of a "do not feed the ghost" control.

### Limitations of the cache workaround

- **L1-only assumption.** Correctness of the current CMO backend depends on
  the L1-only cache model documented by GOWIN. If an L2 cache were present
  and write-back on a future target, the current settings would not maintain
  it. The optional L2 cases are not validated.
- **No general uncached alias.** This software image does not configure a
  general uncached DDR alias/PMA region; drivers rely on the DMA API and
  cache maintenance. Custom bare-metal code or drivers that touch DMA
  buffers directly must use cache-line-aligned buffers (32-byte lines),
  pad/share lines carefully, and perform their own CCTL maintenance.
- **Cache-line granularity.** Doing cache maintenance on part of a line
  affects the whole line; never put a DMA buffer and unrelated live data in
  the same 32-byte line. The DMA API/bounce buffering handles this for
  standard Linux drivers, but raw DMA or custom code must respect it.
- **No hardware coherency for custom masters.** Any new bus master or
  peripheral integrated into the fabric must either go through the Linux
  DMA API with `dma-noncoherent` / CMO support or implement its own cache
  maintenance contract. Simply connecting a DMA master does not make it
  coherent with the A25 cache.
- **Firmware dependency.** S-mode CCTL access requires
  `MCACHE_CTL.CCTL_SUEN` to be set by earlier firmware (the U-Boot SPL does
  this in the shipped chain). If you replace SPL/OpenSBI with a different
  firmware build, preserve that setting and cache initialization sequence.
- **Single hart / no SMP.** The page-table and atomic workarounds are
  single-hart contracts; multi-hart operation is unsupported.

## Practical checklist

- Use the kernel, U-Boot, OpenSBI, toolchain and rootfs from this repository
  together; do not mix in glibc or unpatched musl userlands.
- Build custom userland with the shipped toolchain defaults (no A extension)
  or link against the primed helpers; never select the software-CAS musl
  variant.
- Do not enable SMP, an L2 cache provider, or optional L2 maintenance
  options without new hardware validation.
- Keep DMA buffers 32-byte cache-line aligned and avoid sharing a cache line
  between DMA and non-DMA data.
- If you add a peripheral master, document and test its cache-maintenance /
  `dma-noncoherent` contract.
- Keep `MCACHE_CTL.CCTL_SUEN` enabled in firmware when entering S-mode.
- Treat "why Andes doesn't see it" theories as theories; if someone has the
  official GOWIN/Andes statement, please share it so this page can stop
  carrying a speculation section.

## Related documents and public references

- [status.md](status.md) — current limitations and roadmap
- [performance-history.md](performance-history.md) — performance/bring-up
  pitfalls
- [LiteX linux-on-litex-vexriscv PR #463](https://github.com/litex-hub/linux-on-litex-vexriscv/pull/463)
  — public Gowin AE350 Linux profile and primed-LR/SC measurements
- [Andes `meta-andes` BSP](https://github.com/andestech/meta-andes)
  — public multi-core AE350/A25MP reference Yocto layer (assumes standard
  A-extension atomics)
