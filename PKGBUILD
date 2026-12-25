# Maintainer: GrandBIRDLizard (Bitmap-Basilisk-lqx)
# Based on the upstream damentz/linux-lqx Arch packaging recipe.
# customize_config.sh supplies the Bitmap-Basilisk policy.

### SOURCE VERSION
_major=7.3
_srcname=linux-${_major}
_lqxpatchname=liquorix-package
_lqxpatchrel=17
_lqxpatchver=${_lqxpatchname}-${_major}-${_lqxpatchrel}

pkgbase=bitmap-basilisk-lqx
pkgver=7.3.11.lqx1
pkgrel=1
pkgdesc='Bitmap-Basilisk Liquorix X3D tuned test kernel'
url='https://github.com/GrandBIRDLizard/bitmap-basilisk-lqx'
arch=(x86_64)
license=(GPL-2.0-only)

pkgname=("$pkgbase" "$pkgbase-headers" "$pkgbase-docs")

makedepends=(
  bc cpio gettext git libelf pahole perl python
  rust rust-src rust-bindgen
  tar xz zstd clang llvm
)
options=(!debug !strip)

source=(
  "https://cdn.kernel.org/pub/linux/kernel/v7.x/${_srcname}.tar.xz"
  "https://cdn.kernel.org/pub/linux/kernel/v7.x/${_srcname}.tar.sign"
  "https://github.com/damentz/${_lqxpatchname}/archive/${_major}-${_lqxpatchrel}.tar.gz"
  'customize_config.sh'
)
validpgpkeys=(
  'ABAF11C65A2970B130ABE3C479BE3E4300411886' # Linus Torvalds
  '647F28654894E3BD457199BE38DBBDC86092693E' # Greg Kroah-Hartman
)
sha512sums=('14b99ea7cc2adc0798a183ac5f3e184587f2496c3b2d1d53b625574389891c69e8be375b5d03875fe859b09ac9314aa15da604087274ba815671135bd6a0e590'
            'SKIP'
            'f344053440bfc93eed5aaf4d2d5c326ce7ef5cf78ae59d898dd99362b46289474f2a48697dc44ee1e6fe6431bb761eab6008e7c49acf7ff1ee2cd7ddcdea660e'
            '0200c10a2ca9e5a333bff0c2d44de2e46a2ce65919b77f1d4a5d895890cedbc04a8adf28716b9cfec62a97b227e8a3acb14d6155e11d461eef7a95a713297c10')

export KBUILD_BUILD_HOST=archlinux
export KBUILD_BUILD_USER=$pkgbase
export KBUILD_BUILD_TIMESTAMP="$(date -Ru${SOURCE_DATE_EPOCH:+d @$SOURCE_DATE_EPOCH})"

prepare() {
  cd "${srcdir}/${_srcname}"

  local _lqxroot="${srcdir}/${_lqxpatchver}/linux-liquorix/debian"
  local _patchfolder="${_lqxroot}/patches"
  local _baseconfig="${_lqxroot}/config/kernelarch-x86/config-arch-64"
  local _series line

  echo '[*] Applying Liquorix patches...'
  [[ -f "${_patchfolder}/series" && -f "$_baseconfig" ]] || {
    error 'Liquorix patch series or Arch base configuration missing'
    return 1
  }
  _series=$(grep -E '^(zen|lqx)/' "${_patchfolder}/series") || {
    error 'No Liquorix kernel patches found in series'
    return 1
  }
  while IFS= read -r line; do
    echo "[*] Applying patch: $line"
    patch -Np1 --batch -i "${_patchfolder}/${line}" || return 1
  done <<< "$_series"

  echo '[*] Setting local version...'
  echo "-$pkgrel" > localversion.10-pkgrel
  echo "-${pkgbase}" > localversion.20-pkgname

  echo '[*] Installing upstream Liquorix Arch configuration...'
  cp "$_baseconfig" .config
  make olddefconfig || return 1

  # Retain upstream Arch integration; the overlay remains final authority.
  scripts/config -e DEBUG_INFO_DWARF5
  scripts/config --set-str SECURITY_TOMOYO_POLICY_LOADER /usr/bin/tomoyo-init
  scripts/config --set-str SECURITY_TOMOYO_ACTIVATION_TRIGGER /usr/lib/systemd/systemd
  scripts/config --set-str LSM 'landlock,lockdown,yama,bpf'

  echo '[*] Applying Bitmap-Basilisk configuration policy...'
  bash "${srcdir}/customize_config.sh" || return 1
  make olddefconfig || return 1

  # UKI / initramfs and external modules must be supported by the final config.
  local sym
  for sym in EFI EFI_STUB BLK_DEV_INITRD MODULES; do
    grep -qx "CONFIG_${sym}=y" .config || {
      error "Required boot configuration CONFIG_${sym}=y is missing"
      return 1
    }
  done

  echo '[*] Final scheduler/configuration summary:'
  grep -E '^(CONFIG_(SCHED_ALT|SCHED_BMQ|SCHED_PDS|SCHED_CLASS_EXT|PREEMPT_LAZY|HZ_1000|NO_HZ_IDLE|NO_HZ_FULL|DEBUG_INFO_BTF|X86_AMD_PSTATE_DEFAULT_MODE)=|# CONFIG_(SCHED_ALT|SCHED_BMQ|SCHED_PDS|SCHED_CLASS_EXT|PREEMPT_LAZY|NO_HZ_IDLE|NO_HZ_FULL) is not set)' .config || true

  make -s kernelrelease > version || return 1
  cp .config "${startdir}/config.last"
  echo "[*] Prepared $pkgbase version $(<version)"
}

build() {
  cd "${srcdir}/${_srcname}"
  make all || return 1

  # Keep BTF header available for scheduler development when supported.
  if grep -qx 'CONFIG_DEBUG_INFO_BTF=y' .config; then
    make -C tools/bpf/bpftool vmlinux.h feature-clang-bpf-co-re=1 ||
      warning 'Optional vmlinux.h generation failed; kernel build is still valid'
  fi
}

package_bitmap-basilisk-lqx() {
  pkgdesc="The $pkgdesc kernel and modules"
  depends=(coreutils kmod mkinitcpio)
  optdepends=(
    'linux-firmware: firmware images needed for some devices'
    'wireless-regdb: wireless regulatory database'
    'sof-firmware: Sound Open Firmware support'
  )

  cd "${srcdir}/${_srcname}"
  local modulesdir="$pkgdir/usr/lib/modules/$(<version)"

  echo '[*] Installing kernel image and package identity...'
  install -Dm644 "$(make -s image_name)" "$modulesdir/vmlinuz"
  printf '%s\n' "$pkgbase" | install -Dm644 /dev/stdin "$modulesdir/pkgbase"

  echo '[*] Installing modules...'
  make INSTALL_MOD_PATH="$pkgdir/usr" INSTALL_MOD_STRIP=1 \
    DEPMOD=/doesnt/exist modules_install || return 1
  rm -f "$modulesdir/build" "$modulesdir/source"
}

package_bitmap-basilisk-lqx-headers() {
  pkgdesc="Headers and scripts for building modules for the $pkgdesc kernel"
  depends=("$pkgbase=$pkgver-$pkgrel" pahole)
  provides=(LINUX-HEADERS)

  cd "${srcdir}/${_srcname}"
  local builddir="$pkgdir/usr/lib/modules/$(<version)/build"

  echo '[*] Installing build files...'
  install -Dt "$builddir" -m644 .config Makefile Module.symvers System.map \
    localversion.* version vmlinux
  if [[ -f tools/bpf/bpftool/vmlinux.h ]]; then
    install -Dt "$builddir" -m644 tools/bpf/bpftool/vmlinux.h
  fi
  install -Dt "$builddir/kernel" -m644 kernel/Makefile
  install -Dt "$builddir/arch/x86" -m644 arch/x86/Makefile
  cp -at "$builddir" scripts
  ln -srt "$builddir" "$builddir/scripts/gdb/vmlinux-gdb.py"

  if [[ -f tools/objtool/objtool ]]; then
    install -Dt "$builddir/tools/objtool" tools/objtool/objtool
  fi
  if [[ -f tools/bpf/resolve_btfids/resolve_btfids ]]; then
    install -Dt "$builddir/tools/bpf/resolve_btfids" tools/bpf/resolve_btfids/resolve_btfids
  fi

  echo '[*] Installing headers...'
  cp -at "$builddir" include
  cp -at "$builddir/arch/x86" arch/x86/include
  install -Dt "$builddir/arch/x86/kernel" -m644 arch/x86/kernel/asm-offsets.s

  # Additional external-module headers retained from upstream packaging.
  install -Dt "$builddir/drivers/md" -m644 drivers/md/*.h
  install -Dt "$builddir/net/mac80211" -m644 net/mac80211/*.h
  install -Dt "$builddir/drivers/media/i2c" -m644 drivers/media/i2c/msp3400-driver.h
  install -Dt "$builddir/drivers/media/usb/dvb-usb" -m644 drivers/media/usb/dvb-usb/*.h
  install -Dt "$builddir/drivers/media/dvb-frontends" -m644 drivers/media/dvb-frontends/*.h
  install -Dt "$builddir/drivers/media/tuners" -m644 drivers/media/tuners/*.h
  install -Dt "$builddir/drivers/iio/common/hid-sensors" -m644 drivers/iio/common/hid-sensors/*.h

  echo '[*] Installing Kconfig files...'
  find . -name 'Kconfig*' -exec install -Dm644 {} "$builddir/{}" \;

  echo '[*] Installing Rust build files, if present...'
  local file
  for file in rust/*.rmeta rust/*.so; do
    [[ -f "$file" ]] || continue
    if [[ "$file" == *.rmeta ]]; then
      install -Dt "$builddir/rust" -m644 "$file"
    else
      install -Dt "$builddir/rust" "$file"
    fi
  done

  echo '[*] Installing unstripped VDSO...'
  make INSTALL_MOD_PATH="$pkgdir/usr" vdso_install link= || return 1

  echo '[*] Removing unneeded architectures and loose build artifacts...'
  local dir
  for dir in "$builddir"/arch/*/; do
    [[ "$dir" = */x86/ ]] && continue
    rm -r "$dir"
  done
  rm -rf "$builddir/Documentation"
  find -L "$builddir" -type l -delete
  find "$builddir" -type f -name '*.o' -delete

  echo '[*] Stripping build tools...'
  while read -rd '' file; do
    case "$(file -Sib "$file")" in
      application/x-sharedlib\;*)      strip -v $STRIP_SHARED "$file" ;;
      application/x-archive\;*)        strip -v $STRIP_STATIC "$file" ;;
      application/x-executable\;*)     strip -v $STRIP_BINARIES "$file" ;;
      application/x-pie-executable\;*) strip -v $STRIP_SHARED "$file" ;;
    esac
  done < <(find "$builddir" -type f -perm -u+x ! -name vmlinux -print0)
  strip -v $STRIP_STATIC "$builddir/vmlinux"

  mkdir -p "$pkgdir/usr/src"
  ln -sr "$builddir" "$pkgdir/usr/src/$pkgbase"
}

package_bitmap-basilisk-lqx-docs() {
  pkgdesc="Documentation for the $pkgdesc kernel"
  depends=("$pkgbase=$pkgver-$pkgrel")

  cd "${srcdir}/${_srcname}"
  local docdir="$pkgdir/usr/lib/modules/$(<version)/build/Documentation"
  local src dst
  while read -rd '' src; do
    dst="${src#Documentation/}"
    install -Dm644 "$src" "$docdir/${dst#output/}"
  done < <(find Documentation -name '.*' -prune -o -type f -print0)

  mkdir -p "$pkgdir/usr/share/doc"
  ln -sr "$docdir" "$pkgdir/usr/share/doc/$pkgbase"
}
