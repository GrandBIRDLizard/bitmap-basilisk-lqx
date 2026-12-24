# bitmap-basilisk-lqx

`bitmap-basilisk-lqx` is a **Liquorix-based X3D-oriented test kernel** for modern AMD desktop systems.

It is built as a practical development base for:

- **low-latency desktop behavior**
- **mixed-workload responsiveness**
- **BMQ-first scheduler experimentation when available**
- **`sched_ext` / BPF / BTF scheduler experimentation**
- **cleaner interaction with `x3dctl`**
- **real-world X3D tuning rather than generic distro defaults**

This project is currently a **GitHub-first development/test kernel** and is **not yet finalized for AUR**.

---

## What it is

`bitmap-basilisk-lqx` starts from a **Liquorix kernel base** and applies a focused configuration policy for:

- **AMD X3D systems**
- **low-latency desktop use**
- **scheduler experimentation**
- **better policy alignment with `x3dctl`**

---


## Relationship to x3dctl

`x3dctl` is the **user-space policy layer**.  
`bitmap-basilisk-lqx` is the **kernel-side execution layer**.

In simple terms:

- **`x3dctl`** decides what kind of workload is running
- **`bitmap-basilisk-lqx`** provides a kernel base that is easier to steer and reason about

The goal is not to fight generic scheduler behavior with more user-space hacks.

The goal is:

- **clearer policy**
- **cleaner scheduling behavior**
- **more repeatable results**

---

## Current configuration direction

- **Liquorix base**

```
--- Block Layer ----------------------------------------

Default scheduler..............: mq-deadline -> kyber (mq) / bfq (sq)

--- Virtual Memory Subsystem ---------------------------

Background-reclaim hugepages...:   no   ->   yes
Compact Unevictable............:   yes  ->   no
Watermark boost factor.........:   1.5  ->   0

--- PDS/BMQ CPU Scheduler ------------------------------

Scheduling timeslice...........:   4    ->   2    ms

--- CPUFreq Settings -----------------------------------

Ondemand sampling down factor..:   1    ->   5
Ondemand default up threshold..:  80    ->  55
Ondemand micro up threshold....:  95    ->  60

--- Split/Bus lock detection ---------------------------

Split Lock Detection...........:   on   ->   off
Split Lock Mitigate............:   1    ->   0
```

- BMQ Process Scheduler: Favors predictable behavior over complex heuristics *Default:* Though, you may use whichever you like, until I'm distributing here, and on the AUR *You will need to compile yourself pre-release.*.
- PDS Process Scheduler: Fair process scheduler for gaming, multimedia, and real-time loads.
- High Resolution Scheduling: 1000hz tick rate for precise low jitter task scheduling.
- Preemptible tree-based hierarchical RCU: RCU implementation for real-time systems.
- Hard Kernel Preemption: Most aggressive kernel preemption before requiring real-time patches. Guarantees responsive system under high intensity mixed workload scenarios.
- Optimized Disk I/O: Uses Kyber for multiqueue devices and BFQ for single queue devices, providing best responsiveness under high IO.
- TCP BBR3 Congestion Control: Fast congestion control, maximizes throughput, guaranteeing higher speeds than Cubic.

---

### The Basilisk's grip on the system lies around these features and enables a practical X3D-focused baseline for **all** Multi-CCD Ryzen chips:

- **`sched_ext` support where compatible with the selected scheduler (not guaranteed with BMQ)**
- **BPF / BTF support for varied scheduler work**
- **AMD X3D / AMD P-State / CPPC-related support**
- **1000 Hz tick + high-resolution timers**
- **`NO_HZ_IDLE` baseline**
- **`NO_HZ_FULL` disabled in the current baseline**
- **BMQ / `SCHED_ALT` as a preferred path when the tree supports it**

Project is in active development and may change as it matures.

---

### UNIX-style view

- `x3dctl` does **one job**: define and apply workload policy
- `bitmap-basilisk` does **one job**: schedule in a way that respects that policy

Each layer stays simple.  
Each layer stays focused.  
Together, they produce behavior that is stronger than either one alone.

---

## Fun fact about the name:

The name **bitmap-basilisk** is intentional.

### `bitmap`
This references the heart of **BMQ**:

- bitmap-based runnable task tracking
- fast priority lookup
- low-overhead dispatch
- simple, direct scheduler logic

### `basilisk`
A basilisk is a predator: focused, selective, and lethal.

That mirrors what this patch tries to make BMQ do:

- stop treating all runnable work as equal
- identify what matters most
- protect the important workload
- place tasks with purpose instead of passively distributing them

**BMQ provides the fast bitmap eyes.  
bitmap-basilisk gives it the instinct to strike deliberately.**

That is the whole idea:

---

## Design philosophy

`bitmap-basilisk` follows a simple philosophy:

- **Do less, but do it deliberately**
- **Favor predictable behavior over complex heuristics**
- **Preserve low scheduler overhead**
- **Improve real desktop feel, not just synthetic throughput**
- **Make kernel behavior cooperate with user-space policy**
- **Keep scheduler paths swappable and testable**
- **Stay small, understandable, and composable**

This is not a “kitchen sink” scheduler patch.

---
## Build and install (Arch Linux)

This is a source-built test kernel, not an AUR package. You will need the usual Arch build tools (`base-devel`, `git`) and sufficient free disk space for a kernel build. The PKGBUILD installs additional build dependencies with `makepkg -s`.

```sh
git clone https://github.com/GrandBIRDLizard/bitmap-basilisk-lqx.git
cd bitmap-basilisk-lqx
MAKEFLAGS="-j$(nproc)" makepkg -Cso
```

Inspect `config.last` before compiling, particularly the resolved scheduler, tick mode and embedded command-line settings:

```sh
grep -E 'CONFIG_(SCHED_ALT|SCHED_BMQ|HZ_1000|NO_HZ_IDLE|CMDLINE_BOOL|X86_AMD_PSTATE)' config.last
```

If preparation succeeds and the configuration is what you intended:

```sh
MAKEFLAGS="-j$(nproc)" makepkg -efsi
```

`-e` reuses the prepared source tree. On subsequent clean builds, use `MAKEFLAGS="-j$(nproc)" makepkg -Csi` instead. Build as an ordinary user; `makepkg -i` calls pacman for installation.

### UKI / systemd-boot (optional)

If you use `mkinitcpio` with a Unified Kernel Image, create `/etc/mkinitcpio.d/bitmap-basilisk-lqx.preset` **before installing**:

```sh
ALL_kver="/boot/vmlinuz-bitmap-basilisk-lqx"
PRESETS=('default')
default_uki="/boot/EFI/Linux/bitmap-basilisk-lqx.efi"
```

These paths assume your EFI System Partition is mounted at `/boot`. Confirm that your installed kernel package and mkinitcpio hooks place the kernel at the matching path. Generate or regenerate the image as needed:

```sh
sudo mkinitcpio -p bitmap-basilisk-lqx
sudo bootctl list
sudo bootctl set-oneshot bitmap-basilisk-lqx.efi
```

Reboot and confirm the running kernel with `uname -r`. Keep a known-working kernel installed and selectable as a fallback. **Review kernel boot arguments**, especially any inherited `amd_pstate=disable`; the current policy targets AMD P-State active/EPP mode.

### Field notes

On a Ryzen 9 9900X3D and Radeon RX 9070 XT, my desktop and gaming experience has been notably responsive, at native 1440p with FSR upscaling, VRR at 120 Hz and an external 117 FPS cap, I observed approximately 115–117 FPS averages across most games I play From MH Wilds, to Cyberpunk 2077, usual 1% lows within a delta of 10fps, with a much lower than stock CPU package power, while also running an Electron app. These are informal observations from one setup, **not controlled benchmarks or guaranteed results**. I was also using my tool X3Dctl(the driving force behind this optimized kernel). I Will have a collection of controlled benchmark results after I've, used it a while my self, and have tested for edge cases with different workloads. They will pe posted in X3Dctl's repo/discussions.  

---

## License

This project is licensed under GPL-2.0-only.

### Contact

Please use repository issues for:
- build failures
- config regressions
- scheduler behavior reports
- compatibility notes

For project-related contact:

https://github.com/GrandBIRDLizard
