#!/usr/bin/env bash
# ************NOTE*************
# THIS SCRIPT IS SET TO BUILD ON MY 24 CORE MACHINE. 
# IF YOU WISH TO USE THIS AUTOMATED SCRIPT TO UPDATE THE KERNEL VER.
# YOU WILL BE INSTRUCTED TO "Build with: MAKEFLAGS='-j22' makepkg -efsi". REPLACE '-j22' WITH THE NUMBER OF CORES YOU WISH TO BUILD ON.
#***********END NOTE***********        
# Bitmap-Basilisk-LQX :: upstream version update and staged compatibility check
# Copyright (C) 2026 GrandBIRDLizard
# SPDX-License-Identifier: GPL-2.0-only
#
# Does not build, install, edit /boot, or change the running kernel.
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
cd "$repo"

say() { printf '[*] %s\n' "$*"; }
die() { printf '[ERR] %s\n' "$*" >&2; exit 1; }
require() { command -v "$1" >/dev/null 2>&1 || die "Missing '$1' (install it first)."; }
confirm() {
  local answer
  [[ -t 0 ]] || return 1
  read -r -p "$1 [y/N] " answer || return 1
  [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]]
}

[[ $EUID -ne 0 ]] || die 'Run as a normal user, not root.'
[[ -f PKGBUILD && -f customize_config.sh ]] || die 'Expected PKGBUILD and customize_config.sh beside this script.'
for tool in git curl sed grep sort awk makepkg updpkgsums sha512sum mktemp python3 diff; do require "$tool"; done
bash -n PKGBUILD customize_config.sh


# Support exactly the pinned schema used by Bitmap-Basilisk. Does not source
# arbitrary PKGBUILD code merely to read version metadata.
read_field() {
  local name=$1
  local value
  value=$(sed -n "s/^${name}=//p" PKGBUILD)
  [[ -n "$value" && "$value" != *$'\n'* ]] || die "Missing or duplicate ${name} in PKGBUILD."
  printf '%s' "$value"
}
old_major=$(read_field _major)
old_patch=$(read_field _lqxpatchrel)
old_ver=$(read_field pkgver)
old_rel=$(read_field pkgrel)
[[ $old_major =~ ^[0-9]+\.[0-9]+$ && $old_patch =~ ^[0-9]+$ && $old_ver =~ ^[0-9]+\.[0-9]+\.[0-9]+\.lqx[0-9]+$ && $old_rel =~ ^[0-9]+$ ]] || die 'Unexpected PKGBUILD version syntax.'

say "Current: Linux ${old_major}, Liquorix ${old_major}-${old_patch}, package ${old_ver}-${old_rel}"
say 'Discovering upstream Liquorix packaging tags...'


# Only numerical release tags are allowed into URL paths and substitutions.
tag=$(git ls-remote --tags --refs https://github.com/damentz/liquorix-package.git \
  | awk -F/ '{print $NF}' \
  | grep -E '^[0-9]+\.[0-9]+-[0-9]+$' \
  | sort -V | tail -n 1) || die 'Could not discover upstream release tags.'
[[ $tag =~ ^([0-9]+)\.([0-9]+)-([0-9]+)$ ]] || die "Unexpected upstream tag: ${tag}"
major="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}"
patch="${BASH_REMATCH[3]}"

say "Latest packaging tag found: ${tag}"
changelog_url="https://raw.githubusercontent.com/damentz/liquorix-package/${tag}/linux-liquorix/debian/changelog"
changelog=$(curl --fail --silent --show-error --location --retry 2 "$changelog_url") || die 'Cannot read tagged Liquorix changelog.'
header=${changelog%%$'\n'*}
merge=$(printf '%s\n' "$changelog" | grep -m 1 -E '^[[:space:]]*\* merge v[0-9]+\.[0-9]+\.[0-9]+$' || true)
[[ "$header" == "linux-liquorix (${tag}) "* ]] || die "Changelog header does not match tag ${tag}."
[[ $merge =~ merge\ v([0-9]+\.[0-9]+\.[0-9]+)$ ]] || die 'No kernel release merge in latest changelog entry; review tag manually.'
base="${BASH_REMATCH[1]}"
[[ $base == "${major}."* ]] || die "Kernel ${base} does not match patch tag ${tag}."


# Require the changelog's latest package revision to be -1, as PKGBUILD
# explicitly generates an lqx1 kernel, does not guess when it changes.
versionline=$(printf '%s\n' "$changelog" | grep -m 1 -E '^[[:space:]]*\* update version to ' || true)
[[ "$versionline" == *"update version to ${base}-1" ]] || die "Cannot prove lqx1 maps to ${tag}; latest entry: ${versionline}"
new_ver="${base}.lqx1"
if [[ "$new_ver" == "$old_ver" ]]; then
  new_rel=$((10#$old_rel + 1))
else
  new_rel=1
fi

# Guard against downgrades or repackaging a previously known tag.
if [[ "${major}-${patch}" == "${old_major}-${old_patch}" && "$new_ver" == "$old_ver" ]]; then
  say 'Already tracking the latest verified Liquorix packaging release.'
  exit 0
fi
if [[ $(printf '%s\n' "$old_major" "$major" | sort -V | head -n1) != "$old_major" ]]; then
  die "Latest discoverable tag ${tag} is older than current major ${old_major}."
fi
if [[ "$major" == "$old_major" ]] && (( 10#$patch < 10#$old_patch )); then
  die "Latest discoverable tag ${tag} is older than current patch revision ${old_patch}."
fi

say "Candidate: Linux ${major}, Liquorix ${tag}, package ${new_ver}-${new_rel}"
say 'Preparing an isolated staging tree; existing src/, pkg/, and packages are untouched.'
stage=$(mktemp -d "${repo}/.update-stage.XXXXXXXX")
say "Staging directory: ${stage}"
cp -p PKGBUILD customize_config.sh "$stage/"

# Strict, anchored substitutions. The source template remains otherwise intact.
export NEW_MAJOR="$major" NEW_PATCH="$patch" NEW_VER="$new_ver" NEW_REL="$new_rel"
python3 - "$stage/PKGBUILD" <<'PY'
import os, pathlib, re, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
for key, value in (("_major", os.environ["NEW_MAJOR"]),
                   ("_lqxpatchrel", os.environ["NEW_PATCH"]),
                   ("pkgver", os.environ["NEW_VER"]),
                   ("pkgrel", os.environ["NEW_REL"])):
    s, n = re.subn(rf"(?m)^{re.escape(key)}=[^\n]*$", f"{key}={value}", s)
    if n != 1:
        raise SystemExit(f"Expected exactly one assignment for {key}; found {n}")
p.write_text(s)
PY
bash -n "$stage/PKGBUILD"

say 'Regenerating source archive checksums in staging (updpkgsums)...'
if ! (cd "$stage" && updpkgsums); then
  die "Checksum update failed. Original files unchanged. Inspect: ${stage}"
fi
say 'Verifying sources, applying patches, and resolving final Kconfig in staging...'
if ! (cd "$stage" && makepkg -o -s); then
  die "Staged makepkg preparation failed. Original files unchanged. Inspect: ${stage}"
fi

resolved="$stage/config.last"
[[ -f "$resolved" ]] || die 'No resolved config.last from preparation.'
check() {
  local pattern=$1 description=$2
  grep -Fxq -- "$pattern" "$resolved" || die "Compatibility check failed: ${description}. Staging retained at ${stage}"
  say "PASS: ${description}"
}
check 'CONFIG_SCHED_ALT=y' 'alternate scheduler enabled'
check 'CONFIG_SCHED_BMQ=y' 'BMQ scheduler enabled'
check '# CONFIG_SCHED_PDS is not set' 'PDS disabled'
check 'CONFIG_HZ_1000=y' '1000 Hz tick'
check 'CONFIG_NO_HZ_IDLE=y' 'tickless idle'
check 'CONFIG_X86_AMD_PSTATE=y' 'AMD P-State built-in'
check 'CONFIG_X86_AMD_PSTATE_DEFAULT_MODE=3' 'AMD P-State active/EPP default'
check '# CONFIG_CMDLINE_BOOL is not set' 'no injected Liquorix command line'
check 'CONFIG_DEBUG_INFO_BTF=y' 'BTF available'

printf '\n'
say 'Compatibility checks passed. Version changes for review:'
diff -u -- PKGBUILD "$stage/PKGBUILD" || [[ $? -eq 1 ]]
printf '\n'
say 'Nothing has been installed or overwritten in the original tree.'
if ! confirm 'Promote this prepared source and the updated PKGBUILD?'; then
  say "Kept original tree intact. Staging retained at: ${stage}"
  say "Review there, or remove with: rm -rf -- '${stage}'"
  exit 0
fi

# Never removes the old source unless user approves the promotion 
# preparation passed. Preserve old source in staging for optional rollback.
# Reject archive collisions before modifying any existing build directory.
shopt -s nullglob
for sourcefile in "$stage"/*.tar.xz "$stage"/*.tar.sign "$stage"/*.tar.gz; do
  dest="$repo/${sourcefile##*/}"
  if [[ -f "$dest" && $(sha512sum "$sourcefile" | awk '{print $1}') != "$(sha512sum "$dest" | awk '{print $1}')" ]]; then
    die "Archive collision with different content: $dest. Original tree unchanged."
  fi
done
shopt -u nullglob

if [[ -e src ]]; then mv -- src "$stage/previous-src"; fi
if [[ -e pkg ]]; then mv -- pkg "$stage/previous-pkg"; fi
mv -- "$stage/src" "$repo/src"
cp -p "$stage/PKGBUILD" "$repo/PKGBUILD"
cp -p "$stage/config.last" "$repo/config.last"


# Preserve freshly downloaded verified source archives for makepkg -e.
shopt -s nullglob
for sourcefile in "$stage"/*.tar.xz "$stage"/*.tar.sign "$stage"/*.tar.gz; do
  dest="$repo/${sourcefile##*/}"
  if [[ -f "$dest" ]]; then
    if [[ $(sha512sum "$sourcefile" | awk '{print $1}') != "$(sha512sum "$dest" | awk '{print $1}')" ]]; then
      die "Archive collision with different content: $dest. Check staging: $stage"
    fi
    rm -- "$sourcefile"
  else
    mv -- "$sourcefile" "$dest"
  fi
done
shopt -u nullglob
say "Promoted ${new_ver}-${new_rel} and its prepared src/. Build with: MAKEFLAGS='-j22' makepkg -efsi"

if [[ -d "$stage/previous-src" || -d "$stage/previous-pkg" ]]; then
  if confirm 'Delete the superseded src/pkg staging backups now?'; then
    rm -rf -- "$stage/previous-src" "$stage/previous-pkg"
    say 'Superseded build directories removed.'
  else
    say "Previous build directories kept at: ${stage}/previous-{src,pkg}"
  fi
fi

# Package archives are not in the prepared source tree.
# Delete matching old version files after explicit confirmation.
old_packages=("$repo"/bitmap-basilisk-lqx-*.pkg.tar.*)
if (( ${#old_packages[@]} )); then
  say "Found ${#old_packages[@]} existing package archive(s) / signature(s)."
  printf '  %s\n' "${old_packages[@]##*/}"
  if confirm 'Delete these old package archives? (retain copies for rollback if unsure)'; then
    rm -f -- "${old_packages[@]}"
    say 'Old package archives removed.'
  else
    say 'Old package archives preserved.'
  fi
fi

say "Upgrade preparation complete. Staging directory: ${stage}"
say "Next: MAKEFLAGS='-j22' makepkg -efsi"
