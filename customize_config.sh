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


