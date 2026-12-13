#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Copyright (C) 2026 GrandBIRDLizard

set -euo pipefail

cfg() {
  ./scripts/config "$@"
}

try_enable() {
  local sym="$1"
  echo "  [+] Trying to enable $sym"
  cfg --enable "$sym" || echo "  [!] Could not enable $sym"
}

try_disable() {
  local sym="$1"
  echo "  [-] Trying to disable $sym"
  cfg --disable "$sym" || echo "  [!] Could not disable $sym"
}

try_module() {
  local sym="$1"
  echo "  [m] Trying to set module $sym"
  cfg --module "$sym" || echo "  [!] Could not set module $sym"
}

# Check the resolved Kconfig value, not the requested value.
# An absent symbol is distinct from an explicitly disabled symbol.
config_matches() {
  local sym="$1"
  local want="$2"
  local cfgline="CONFIG_${sym}"

  case "$want" in
    n) grep -Fxq "# ${cfgline} is not set" .config ;;
    y|m|[0-9]*) grep -Fxq "${cfgline}=${want}" .config ;;
    *) return 1 ;;
  esac
}

require_set() {
  local sym="$1"
  local want="$2"

  if config_matches "$sym" "$want"; then
    echo "  [ok] CONFIG_${sym}=${want}"
  else
    echo "  [ERR] Expected CONFIG_${sym}=${want}" >&2
    exit 1
  fi
}

warn_if_not() {
  local sym="$1"
  local want="$2"

  if config_matches "$sym" "$want"; then
    echo "  [ok] CONFIG_${sym}=${want}"
  elif grep -Eq "^(CONFIG_${sym}=|# CONFIG_${sym} is not set$)" .config; then
    echo "  [WARN] CONFIG_${sym} did not resolve to ${want}"
  else
    echo "  [WARN] CONFIG_${sym} absent (tree/dependencies may differ)"
  fi
}

if [[ ! -f .config || ! -x scripts/config || ! -f Makefile ]]; then
  echo '[ERR] Run from a configured kernel source tree.' >&2
  exit 1
fi

echo '[*] Applying Bitmap-Basilisk X3D Policy (Liquorix-safe, 7.0+)...'

# Scheduler/BPF/BMQ support

try_enable DEBUG_INFO
try_enable DEBUG_INFO_BTF
try_enable BPF
try_enable BPF_SYSCALL
try_enable BPF_JIT
try_enable BPF_EVENTS

# sched_ext if supported by the selected scheduler implementation.
try_enable SCHED_CLASS_EXT

# Alternate scheduler baseline: BMQ only.
try_enable SCHED_ALT
try_enable SCHED_BMQ
try_disable SCHED_PDS

# X3D topology settings
try_enable AMD_3D_VCACHE
try_enable X86_AMD_PSTATE
try_enable ACPI_CPPC_LIB
try_enable X86_MSR

# AMD P-State active mode (EPP).
echo '  [+] Setting AMD P-State default mode to active (3)'
cfg --set-val X86_AMD_PSTATE_DEFAULT_MODE 3

# CPU frequency governor availability (best effort).
try_enable CPU_FREQ_GOV_PERFORMANCE
try_enable CPU_FREQ_GOV_POWERSAVE
try_enable CPU_FREQ_GOV_SCHEDUTIL

# Disable generic NUMA balancing (existing X3D policy).
try_disable NUMA_BALANCING

# Latency/tick/jitter tuning

try_disable HZ_300
try_disable HZ_250
try_disable HZ_100
try_enable HZ_1000
try_enable HIGH_RES_TIMERS

# Tick modes
try_disable HZ_PERIODIC
try_disable NO_HZ_FULL
try_enable NO_HZ_IDLE

# Optional RCU callback offloading support, if supported.
try_enable RCU_NOCB_CPU

# Hardware/debug
try_module DRM_AMDGPU
try_enable IKCONFIG
try_enable IKCONFIG_PROC
try_enable SCHED_DEBUG

# Console fonts (retain the existing policy).
try_disable FONTS
try_enable FONT_8x8
try_enable FONT_8x16

# Kernel command-line policy
# Prevent Liquorix from injecting boot parameters, including
# amd_pstate=disable. Leave boot options to the administrator.
cfg --set-str CMDLINE ""
try_disable CMDLINE_OVERRIDE
try_disable CMDLINE_BOOL

echo '[*] Resolving dependencies with olddefconfig...'
make olddefconfig

echo '[*] Validating Bitmap-Basilisk baseline...'

# Scheduler baseline (best effort).
warn_if_not SCHED_CLASS_EXT y
warn_if_not SCHED_ALT y
warn_if_not SCHED_BMQ y
warn_if_not SCHED_PDS n

if ! config_matches SCHED_BMQ y; then
  echo '  [WARN] BMQ was not selected; inspect the resolved scheduler before building.'
fi

if config_matches SCHED_BMQ y && ! config_matches SCHED_CLASS_EXT y; then
  echo '  [INFO] BMQ enabled; sched_ext did not resolve in this configuration.'
fi

# Core latency baseline (hard fail).
require_set HZ_1000 y
require_set HIGH_RES_TIMERS y
require_set NO_HZ_IDLE y

# Kernel command-line policy (hard fail).
require_set CMDLINE_BOOL n

# Best-effort/tree-dependent features (warn only).
warn_if_not DEBUG_INFO y
warn_if_not DEBUG_INFO_BTF y
warn_if_not BPF y
warn_if_not BPF_SYSCALL y
warn_if_not BPF_JIT y
warn_if_not BPF_EVENTS y

warn_if_not AMD_3D_VCACHE y
warn_if_not X86_AMD_PSTATE y
warn_if_not X86_AMD_PSTATE_DEFAULT_MODE 3
warn_if_not ACPI_CPPC_LIB y
warn_if_not X86_MSR y
warn_if_not CPU_FREQ_GOV_PERFORMANCE y
warn_if_not CPU_FREQ_GOV_POWERSAVE y
warn_if_not CPU_FREQ_GOV_SCHEDUTIL y
warn_if_not NUMA_BALANCING n

warn_if_not NO_HZ_FULL n
warn_if_not RCU_NOCB_CPU y

warn_if_not DRM_AMDGPU m
warn_if_not IKCONFIG y
warn_if_not IKCONFIG_PROC y
warn_if_not SCHED_DEBUG y

warn_if_not FONTS n
warn_if_not FONT_8x8 y
warn_if_not FONT_8x16 y

echo
echo '[*] Bitmap-Basilisk config policy complete.'
echo '[*] Final selected config summary:'
grep -E '^(CONFIG_(SCHED_ALT|SCHED_BMQ|SCHED_PDS|SCHED_CLASS_EXT|PREEMPT_LAZY|PREEMPT|BPF|BPF_SYSCALL|BPF_JIT|BPF_EVENTS|DEBUG_INFO|DEBUG_INFO_BTF|X86_AMD_PSTATE|X86_AMD_PSTATE_DEFAULT_MODE|ACPI_CPPC_LIB|X86_MSR|IKCONFIG|IKCONFIG_PROC|HZ_1000|HIGH_RES_TIMERS|NO_HZ_FULL|NO_HZ_IDLE|RCU_NOCB_CPU|CMDLINE_BOOL|CMDLINE_OVERRIDE|CMDLINE|CPU_FREQ_GOV_PERFORMANCE|CPU_FREQ_GOV_POWERSAVE|CPU_FREQ_GOV_SCHEDUTIL)=|# CONFIG_(SCHED_ALT|SCHED_BMQ|SCHED_PDS|SCHED_CLASS_EXT|PREEMPT_LAZY|NUMA_BALANCING|NO_HZ_FULL|NO_HZ_IDLE|CMDLINE_BOOL|CMDLINE_OVERRIDE|CPU_FREQ_GOV_PERFORMANCE|CPU_FREQ_GOV_POWERSAVE|CPU_FREQ_GOV_SCHEDUTIL) is not set)' .config || true
