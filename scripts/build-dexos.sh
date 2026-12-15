#!/usr/bin/env bash
# Rebrand a bootable Pop!_OS ISO with DexOS assets and an Ubuntu GNOME session
# while retaining the upstream installer, kernel, and package repositories.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

usage() {
  cat <<'USAGE'
Usage: sudo scripts/build-dexos.sh <pop-os.iso|https-url> [output.iso]

Builds a customized Pop!_OS ISO with Ubuntu GNOME, the Ubuntu Dock, DexOS
branding, wallpapers, and a GRUB background.
Set POP_OS_ISO_SHA256 to verify the input ISO before it is unpacked.
Set DEXOS_INSTALL_GNOME=0 to skip installing Ubuntu GNOME and the dock.
Set DEXOS_INSTALL_VM_TOOLS=0 to skip virtual-machine guest tools.

Example:
  sudo scripts/build-dexos.sh pop-os.iso dist/dexos-popos.iso
USAGE
}

fail() {
  echo "build-dexos: $*" >&2
  exit 1
}

[[ $# -ge 1 && $# -le 2 ]] || { usage >&2; exit 2; }
[[ "$(id -u)" -eq 0 ]] || fail "run as root (for example, with sudo) so ISO file ownership is preserved"

for command in apt-get chroot curl find md5sum mount mksquashfs sha256sum umount unsquashfs xorriso; do
  command -v "$command" >/dev/null 2>&1 || fail "required command not found: $command"
done

for app_file in "$REPO_ROOT/index.html" "$REPO_ROOT/styles.css" "$REPO_ROOT/app.js"; do
  [[ -s "$app_file" ]] || fail "Dexium Desktop prototype file is missing or empty: $app_file"
done
[[ -d "$REPO_ROOT/assets/app-icons" ]] || fail "Dexium app icon directory is missing"
for app_icon in "$REPO_ROOT"/assets/app-icons/*; do
  [[ -s "$app_icon" ]] || fail "Dexium app icon is missing or empty: $app_icon"
done

for asset in \
  "$REPO_ROOT/assets/dexos-logo.png" \
  "$REPO_ROOT/assets/dexos-wallpaper-midnight.png" \
  "$REPO_ROOT/assets/dexos-wallpaper-aurora.png" \
  "$REPO_ROOT/assets/dexos-wallpaper-dev-pirate.png" \
  "$REPO_ROOT/assets/dexos-wallpaper-dev-jungle.png" \
  "$REPO_ROOT/assets/dexos-wallpaper-dev-city.png" \
  "$REPO_ROOT/assets/dexos-wallpaper-dev-mountains.png" \
  "$REPO_ROOT/assets/dexos-grub-background.png" \
  "$REPO_ROOT/assets/plymouth/dexos/dexos.plymouth" \
  "$REPO_ROOT/assets/plymouth/dexos/dexos.script" \
  "$REPO_ROOT/assets/plymouth/dexos/dexos-logo.png" \
  "$REPO_ROOT/assets/plymouth/dexos/progress-box.png" \
  "$REPO_ROOT/assets/plymouth/dexos/progress-fill.png" \
  "$REPO_ROOT/assets/plymouth/dexos/progress-bg.png" \
  "$REPO_ROOT/assets/plymouth/dexos/progress-cover.png"; do
  [[ -s "$asset" ]] || fail "required branding asset is missing or empty: $asset"
done

INPUT="$1"
OUTPUT="${2:-$REPO_ROOT/dist/dexos-popos.iso}"
if [[ "$INPUT" =~ ^https:// ]]; then
  DOWNLOAD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dexos-download.XXXXXX")"
  trap 'rm -rf -- "$DOWNLOAD_DIR"' EXIT
  INPUT_ISO="$DOWNLOAD_DIR/pop-os.iso"
  echo "Downloading base ISO..."
  curl --fail --location --retry 3 --retry-delay 2 "$INPUT" --output "$INPUT_ISO"
else
  [[ -f "$INPUT" ]] || fail "input ISO does not exist: $INPUT"
  INPUT_ISO="$(realpath -- "$INPUT")"
fi

if [[ -n "${POP_OS_ISO_SHA256:-}" ]]; then
  echo "Checking input ISO SHA-256..."
  printf '%s  %s\n' "$POP_OS_ISO_SHA256" "$INPUT_ISO" | sha256sum --check --status \
    || fail "input ISO SHA-256 does not match POP_OS_ISO_SHA256"
fi

OUTPUT="$(realpath -m -- "$OUTPUT")"
[[ "$OUTPUT" != "$INPUT_ISO" ]] || fail "output path must differ from the input ISO"
mkdir -p -- "$(dirname -- "$OUTPUT")"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dexos-build.XXXXXX")"
ISO_TREE="$WORK_DIR/iso"
ROOTFS="$WORK_DIR/rootfs"
declare -a CHROOT_MOUNTS=()
RESOLV_TOUCHED=0
RESOLV_EXISTED=0
POLICY_TOUCHED=0
POLICY_EXISTED=0

restore_chroot_environment() {
  if [[ "$POLICY_TOUCHED" -eq 1 && -d "$ROOTFS/usr/sbin" ]]; then
    rm -f -- "$ROOTFS/usr/sbin/policy-rc.d"
    if [[ "$POLICY_EXISTED" -eq 1 ]]; then
      cp -a -- "$WORK_DIR/policy-rc.d.backup" "$ROOTFS/usr/sbin/policy-rc.d"
    fi
    POLICY_TOUCHED=0
  fi
  if [[ "$RESOLV_TOUCHED" -eq 1 && -d "$ROOTFS/etc" ]]; then
    rm -f -- "$ROOTFS/etc/resolv.conf"
    if [[ "$RESOLV_EXISTED" -eq 1 ]]; then
      cp -a -- "$WORK_DIR/resolv.conf.backup" "$ROOTFS/etc/resolv.conf"
    fi
    RESOLV_TOUCHED=0
  fi
  for ((index=${#CHROOT_MOUNTS[@]}-1; index>=0; index--)); do
    umount -lf -- "${CHROOT_MOUNTS[index]}" || true
  done
  CHROOT_MOUNTS=()
}

cleanup() {
  restore_chroot_environment
  rm -rf -- "$WORK_DIR"
  [[ -z "${DOWNLOAD_DIR:-}" ]] || rm -rf -- "$DOWNLOAD_DIR"
}
trap cleanup EXIT
mkdir -p -- "$ISO_TREE"

echo "Extracting the original bootable ISO..."
xorriso -osirrox on -indev "$INPUT_ISO" -extract / "$ISO_TREE" >/dev/null

# Pop!_OS 22.04 uses casper/filesystem.squashfs; newer releases can use a
# generated live directory such as casper-<id>/filesystem.squashfs. Accept any
# filesystem.squashfs so incremental upstream layout changes do not break the
# remaster.
SQUASHFS="$(find "$ISO_TREE" -type f -name filesystem.squashfs -print -quit)"
[[ -n "$SQUASHFS" ]] || fail "could not find filesystem.squashfs in the input ISO"
echo "Unpacking ${SQUASHFS#"$ISO_TREE/"}..."
unsquashfs -no-progress -d "$ROOTFS" "$SQUASHFS" >/dev/null

# Install the branded assets and desktop-facing OS name while preserving the
# upstream distribution IDs and package sources used by the installer/updater.
install -d "$ROOTFS/usr/share/dexos" \
  "$ROOTFS/usr/share/dexos/dexium/assets/app-icons" \
  "$ROOTFS/usr/share/backgrounds/dexos" \
  "$ROOTFS/usr/share/pixmaps" \
  "$ROOTFS/usr/share/applications"
install -m 0644 "$REPO_ROOT/assets/dexos-logo.png" \
  "$ROOTFS/usr/share/dexos/dexos-logo.png"
install -m 0644 "$REPO_ROOT/assets/dexos-logo.png" \
  "$ROOTFS/usr/share/pixmaps/dexos.png"
install -m 0644 "$REPO_ROOT/index.html" \
  "$ROOTFS/usr/share/dexos/dexium/index.html"
install -m 0644 "$REPO_ROOT/styles.css" \
  "$ROOTFS/usr/share/dexos/dexium/styles.css"
install -m 0644 "$REPO_ROOT/app.js" \
  "$ROOTFS/usr/share/dexos/dexium/app.js"
cp -a "$REPO_ROOT/assets/app-icons/." \
  "$ROOTFS/usr/share/dexos/dexium/assets/app-icons/"
install -m 0644 "$REPO_ROOT/assets/dexos-logo.png" \
  "$ROOTFS/usr/share/dexos/dexium/assets/dexos-logo.png"
install -m 0644 "$REPO_ROOT/assets/dexos-wallpaper-midnight.png" \
  "$ROOTFS/usr/share/dexos/dexium/assets/dexos-wallpaper-midnight.png"
cat > "$ROOTFS/usr/share/applications/dexium-desktop.desktop" <<'DESKTOP'
[Desktop Entry]
Version=1.0
Type=Application
Name=Dexium Desktop Preview
GenericName=DexOS desktop prototype
Comment=Explore the DexOS Flow Dock, Start menu, and dynamic search
Exec=firefox --new-window file:///usr/share/dexos/dexium/index.html
Icon=/usr/share/pixmaps/dexos.png
Terminal=false
Categories=Utility;Settings;
StartupNotify=true
DESKTOP
install -m 0644 "$REPO_ROOT/assets/dexos-wallpaper-midnight.png" \
  "$ROOTFS/usr/share/backgrounds/dexos/dexos-wallpaper-midnight.png"
install -m 0644 "$REPO_ROOT/assets/dexos-wallpaper-aurora.png" \
  "$ROOTFS/usr/share/backgrounds/dexos/dexos-wallpaper-aurora.png"
install -m 0644 "$REPO_ROOT/assets/dexos-wallpaper-dev-pirate.png" \
  "$ROOTFS/usr/share/backgrounds/dexos/dexos-wallpaper-dev-pirate.png"
install -m 0644 "$REPO_ROOT/assets/dexos-wallpaper-dev-jungle.png" \
  "$ROOTFS/usr/share/backgrounds/dexos/dexos-wallpaper-dev-jungle.png"
install -m 0644 "$REPO_ROOT/assets/dexos-wallpaper-dev-city.png" \
  "$ROOTFS/usr/share/backgrounds/dexos/dexos-wallpaper-dev-city.png"
install -m 0644 "$REPO_ROOT/assets/dexos-wallpaper-dev-mountains.png" \
  "$ROOTFS/usr/share/backgrounds/dexos/dexos-wallpaper-dev-mountains.png"
install -m 0644 "$REPO_ROOT/assets/dexos-grub-background.png" \
  "$ROOTFS/usr/share/backgrounds/dexos/dexos-grub-background.png"

# Configure a graphical GRUB background where GRUB is used. Pop!_OS UEFI
# installs normally use systemd-boot; this setting does not replace that loader.
GRUB_DEFAULTS="$ROOTFS/etc/default/grub"
if [[ -f "$GRUB_DEFAULTS" ]]; then
  sed -i -E '/^GRUB_BACKGROUND=/d; /^GRUB_GFXMODE=/d; /^GRUB_TERMINAL_OUTPUT=/d' "$GRUB_DEFAULTS"
  cat >> "$GRUB_DEFAULTS" <<'GRUB'

# DexOS GRUB background
GRUB_BACKGROUND="/usr/share/backgrounds/dexos/dexos-grub-background.png"
GRUB_GFXMODE=auto
GRUB_TERMINAL_OUTPUT=gfxterm
GRUB
else
  install -d "$ROOTFS/etc/default/grub.d"
  cat > "$ROOTFS/etc/default/grub.d/99-dexos-background.cfg" <<'GRUB'
# DexOS GRUB background
GRUB_BACKGROUND="/usr/share/backgrounds/dexos/dexos-grub-background.png"
GRUB_GFXMODE=auto
GRUB_TERMINAL_OUTPUT=gfxterm
GRUB
fi

cat > "$ROOTFS/etc/dexos-release" <<'RELEASE'
NAME="DexOS"
PRETTY_NAME="DexOS (based on Pop!_OS)"
ID_LIKE="pop ubuntu"
RELEASE

# Change only the human-readable labels; keep ID, VERSION_ID, and related
# upstream values so distro-aware package tooling continues to recognize Pop!_OS.
if [[ -f "$ROOTFS/etc/os-release" ]]; then
  sed -i --follow-symlinks \
    -e 's/^NAME=.*/NAME="DexOS"/' \
    -e 's/^PRETTY_NAME=.*/PRETTY_NAME="DexOS (based on Pop!_OS)"/' \
    "$ROOTFS/etc/os-release"
fi

cat > "$ROOTFS/usr/share/dexos/README.txt" <<'INFO'
DexOS branding assets

DexOS is built from a Pop!_OS installer image. The upstream distribution IDs,
installer, kernel, and package repositories are preserved. OS display names are
branded as DexOS.

Desktop: Ubuntu GNOME session with the Ubuntu Dock on the left (default)
Alternate session: upstream Pop!_OS desktop
Logo: /usr/share/dexos/dexos-logo.png
Wallpapers and GRUB background: /usr/share/backgrounds/dexos/
Dexium preview: /usr/share/dexos/dexium/index.html
Launcher: Dexium Desktop Preview in the applications menu
Release note: /etc/dexos-release
INFO

# Install Ubuntu's GNOME desktop session and Ubuntu Dock by default, while
# retaining the upstream Pop!_OS session as an alternate login choice.
GNOME_DESKTOP="${DEXOS_INSTALL_GNOME:-1}"
VM_TOOLS="${DEXOS_INSTALL_VM_TOOLS:-1}"
case "$GNOME_DESKTOP" in 0|1) ;; *) fail "DEXOS_INSTALL_GNOME must be 1 (default) or 0" ;; esac
case "$VM_TOOLS" in 0|1) ;; *) fail "DEXOS_INSTALL_VM_TOOLS must be 1 (default) or 0" ;; esac

GNOME_PACKAGES=()
VM_PACKAGES=()
if [[ "$GNOME_DESKTOP" -eq 1 ]]; then
  echo "Installing GNOME Shell session, Yaru icons, and Ubuntu Dock..."
  # Do not use the ubuntu-desktop(-minimal) metapackage on Pop!_OS: it pulls
  # Ubuntu's update-manager, which conflicts with Pop!'s update stack.
  GNOME_PACKAGES+=(
    ubuntu-session
    gdm3
    gnome-shell-ubuntu-extensions
    gnome-control-center
    nautilus
    yaru-theme-icon
    yaru-theme-gtk
    dconf-cli
  )
fi
if [[ "$VM_TOOLS" -eq 1 ]]; then
  echo "Installing guest tools for QEMU/KVM, VMware, and VirtualBox..."
  VM_PACKAGES+=(
    qemu-guest-agent
    spice-vdagent
    open-vm-tools
    open-vm-tools-desktop
    virtualbox-guest-utils
    virtualbox-guest-x11
  )
fi

if [[ ${#GNOME_PACKAGES[@]} -gt 0 || ${#VM_PACKAGES[@]} -gt 0 ]]; then
  for mount_source in /dev /proc /sys; do
    mount --bind "$mount_source" "$ROOTFS$mount_source"
    CHROOT_MOUNTS+=("$ROOTFS$mount_source")
  done

  if [[ -e "$ROOTFS/etc/resolv.conf" || -L "$ROOTFS/etc/resolv.conf" ]]; then
    cp -a -- "$ROOTFS/etc/resolv.conf" "$WORK_DIR/resolv.conf.backup"
    RESOLV_EXISTED=1
  fi
  RESOLV_TOUCHED=1
  rm -f -- "$ROOTFS/etc/resolv.conf"
  [[ -r /etc/resolv.conf ]] || fail "host has no readable /etc/resolv.conf for package downloads"
  cp -L -- /etc/resolv.conf "$ROOTFS/etc/resolv.conf"

  if [[ -e "$ROOTFS/usr/sbin/policy-rc.d" || -L "$ROOTFS/usr/sbin/policy-rc.d" ]]; then
    cp -a -- "$ROOTFS/usr/sbin/policy-rc.d" "$WORK_DIR/policy-rc.d.backup"
    POLICY_EXISTED=1
  fi
  POLICY_TOUCHED=1
  printf '%s\n' '#!/bin/sh' 'exit 101' > "$ROOTFS/usr/sbin/policy-rc.d"
  chmod 0755 "$ROOTFS/usr/sbin/policy-rc.d"

  # Prefer GDM so the installed system starts with the Ubuntu GNOME session.
  if [[ "$GNOME_DESKTOP" -eq 1 && -x "$ROOTFS/usr/bin/debconf-set-selections" ]]; then
    printf '%s\n' 'shared/default-x-display-manager select gdm3' \
      | chroot "$ROOTFS" /usr/bin/debconf-set-selections
  fi

  chroot "$ROOTFS" /usr/bin/env DEBIAN_FRONTEND=noninteractive /usr/bin/apt-get update
  if [[ "$VM_TOOLS" -eq 1 ]] \
      && chroot "$ROOTFS" /usr/bin/apt-cache show hyperv-daemons >/dev/null 2>&1; then
    VM_PACKAGES+=(hyperv-daemons)
  fi

  # Install GNOME and guest tools separately so a conflict in one optional set
  # does not block the other. ubuntu-session provides the Ubuntu GNOME session.
  if [[ ${#GNOME_PACKAGES[@]} -gt 0 ]]; then
    if ! chroot "$ROOTFS" /usr/bin/env DEBIAN_FRONTEND=noninteractive \
        /usr/bin/apt-get install --yes --no-install-recommends "${GNOME_PACKAGES[@]}"; then
      echo "Retrying GNOME install with the minimal package set..."
      chroot "$ROOTFS" /usr/bin/env DEBIAN_FRONTEND=noninteractive \
        /usr/bin/apt-get install --yes --no-install-recommends \
        ubuntu-session gdm3 gnome-shell-ubuntu-extensions dconf-cli
    fi
  fi
  if [[ ${#VM_PACKAGES[@]} -gt 0 ]]; then
    chroot "$ROOTFS" /usr/bin/env DEBIAN_FRONTEND=noninteractive \
      /usr/bin/apt-get install --yes --no-install-recommends "${VM_PACKAGES[@]}"
  fi
  chroot "$ROOTFS" /usr/bin/apt-get clean
  restore_chroot_environment
else
  echo "Skipping GNOME desktop and VM guest tools."
fi

if [[ "$GNOME_DESKTOP" -eq 1 ]]; then
  # Make the Ubuntu session/GDM the default, but leave other sessions installed.
  install -d "$ROOTFS/etc/X11" "$ROOTFS/etc/systemd/system" "$ROOTFS/etc/gdm3"
  printf '%s\n' '/usr/sbin/gdm3' > "$ROOTFS/etc/X11/default-display-manager"
  if [[ -e "$ROOTFS/lib/systemd/system/gdm3.service" ]]; then
    ln -sfn /lib/systemd/system/gdm3.service \
      "$ROOTFS/etc/systemd/system/display-manager.service"
  elif [[ -e "$ROOTFS/usr/lib/systemd/system/gdm3.service" ]]; then
    ln -sfn /usr/lib/systemd/system/gdm3.service \
      "$ROOTFS/etc/systemd/system/display-manager.service"
  fi

  GDM_CUSTOM="$ROOTFS/etc/gdm3/custom.conf"
  [[ -e "$GDM_CUSTOM" ]] || : > "$GDM_CUSTOM"
  sed -i -E '/^[[:space:]]*DefaultSession[[:space:]]*=/d' "$GDM_CUSTOM"
  awk '
    /^\[daemon\]$/ { print; print "DefaultSession=ubuntu.desktop"; inserted=1; next }
    { print }
    END { if (!inserted) { print ""; print "[daemon]"; print "DefaultSession=ubuntu.desktop" } }
  ' "$GDM_CUSTOM" > "$WORK_DIR/gdm-custom.conf"
  install -m 0644 "$WORK_DIR/gdm-custom.conf" "$GDM_CUSTOM"

  # Use Ubuntu's normal left-hand dock and Yaru icon theme as system defaults.
  DCONF_DIR="$ROOTFS/etc/dconf/db/local.d"
  install -d "$DCONF_DIR"
  cat > "$DCONF_DIR/00-dexos-ubuntu-desktop" <<'DCONF'
[org/gnome/shell/extensions/dash-to-dock]
dock-position='LEFT'
dock-fixed=true
autohide=false

[org/gnome/desktop/interface]
icon-theme='Yaru'
gtk-theme='Yaru'
DCONF
  chroot "$ROOTFS" /usr/bin/dconf update
fi

# Apply the DexOS wallpaper default after desktop packages install their schemas.
SCHEMA_DIR="$ROOTFS/usr/share/glib-2.0/schemas"
if [[ -f "$SCHEMA_DIR/org.gnome.desktop.background.gschema.xml" ]] \
    && [[ -x "$ROOTFS/usr/bin/glib-compile-schemas" ]]; then
  cat > "$SCHEMA_DIR/99_dexos.gschema.override" <<'SCHEMA'
[org.gnome.desktop.background]
picture-uri='file:///usr/share/backgrounds/dexos/dexos-wallpaper-midnight.png'
SCHEMA
  if grep -q 'key name="picture-uri-dark"' \
      "$SCHEMA_DIR/org.gnome.desktop.background.gschema.xml"; then
    printf '%s\n' \
      "picture-uri-dark='file:///usr/share/backgrounds/dexos/dexos-wallpaper-midnight.png'" \
      >> "$SCHEMA_DIR/99_dexos.gschema.override"
  fi
  chroot "$ROOTFS" /usr/bin/glib-compile-schemas /usr/share/glib-2.0/schemas
fi

# Install DexOS Plymouth boot splash (logo + water-fill progress bar).
# Install DexOS Plymouth boot splash (logo + water-fill progress bar).
# This brands boot/shutdown on systems that use Plymouth (Pop!_OS live/installed).
if [[ -d "$ROOTFS/usr/share/plymouth/themes" ]]; then
  echo "Installing DexOS Plymouth boot splash..."
  install -d "$ROOTFS/usr/share/plymouth/themes/dexos"
  install -m 0644 "$REPO_ROOT/assets/plymouth/dexos/dexos.plymouth" \
    "$ROOTFS/usr/share/plymouth/themes/dexos/dexos.plymouth"
  install -m 0644 "$REPO_ROOT/assets/plymouth/dexos/dexos.script" \
    "$ROOTFS/usr/share/plymouth/themes/dexos/dexos.script"
  install -m 0644 "$REPO_ROOT/assets/plymouth/dexos/dexos-logo.png" \
    "$ROOTFS/usr/share/plymouth/themes/dexos/dexos-logo.png"
  install -m 0644 "$REPO_ROOT/assets/plymouth/dexos/progress-box.png" \
    "$ROOTFS/usr/share/plymouth/themes/dexos/progress-box.png"
  install -m 0644 "$REPO_ROOT/assets/plymouth/dexos/progress-fill.png" \
    "$ROOTFS/usr/share/plymouth/themes/dexos/progress-fill.png"
  install -m 0644 "$REPO_ROOT/assets/plymouth/dexos/progress-bg.png" \
    "$ROOTFS/usr/share/plymouth/themes/dexos/progress-bg.png"
  install -m 0644 "$REPO_ROOT/assets/plymouth/dexos/progress-cover.png" \
    "$ROOTFS/usr/share/plymouth/themes/dexos/progress-cover.png"

  # Configure as default theme and rebuild initramfs. Mounts are restored via
  # restore_chroot_environment, matching the package-install block above.
  for mount_source in /dev /proc /sys; do
    if [[ -d "$mount_source" && -d "$ROOTFS$mount_source" ]]; then
      mount --bind "$mount_source" "$ROOTFS$mount_source"
      CHROOT_MOUNTS+=("$ROOTFS$mount_source")
    fi
  done
  if [[ -e "$ROOTFS/etc/resolv.conf" || -L "$ROOTFS/etc/resolv.conf" ]]; then
    cp -a -- "$ROOTFS/etc/resolv.conf" "$WORK_DIR/resolv.conf.backup"
    RESOLV_EXISTED=1
  fi
  RESOLV_TOUCHED=1
  rm -f -- "$ROOTFS/etc/resolv.conf"
  if [[ -r /etc/resolv.conf ]]; then
    cp -L -- /etc/resolv.conf "$ROOTFS/etc/resolv.conf"
  fi
  if [[ -e "$ROOTFS/usr/sbin/policy-rc.d" || -L "$ROOTFS/usr/sbin/policy-rc.d" ]]; then
    cp -a -- "$ROOTFS/usr/sbin/policy-rc.d" "$WORK_DIR/policy-rc.d.backup"
    POLICY_EXISTED=1
  fi
  POLICY_TOUCHED=1
  printf '%s\n' '#!/bin/sh' 'exit 101' > "$ROOTFS/usr/sbin/policy-rc.d"
  chmod 0755 "$ROOTFS/usr/sbin/policy-rc.d"

  if chroot "$ROOTFS" test -x /usr/sbin/update-alternatives; then
    chroot "$ROOTFS" /usr/sbin/update-alternatives --install \
      /usr/share/plymouth/themes/default.plymouth default.plymouth \
      /usr/share/plymouth/themes/dexos/dexos.plymouth 200 || true
    chroot "$ROOTFS" /usr/sbin/update-alternatives --set \
      default.plymouth /usr/share/plymouth/themes/dexos/dexos.plymouth || true
  fi
  if chroot "$ROOTFS" test -x /usr/sbin/plymouth-set-default-theme; then
    chroot "$ROOTFS" /usr/sbin/plymouth-set-default-theme -R dexos || \
      chroot "$ROOTFS" /usr/sbin/plymouth-set-default-theme dexos || true
  elif chroot "$ROOTFS" test -x /usr/sbin/update-initramfs; then
    # Fallback: rebuild initramfs so the selected alternative is picked up.
    chroot "$ROOTFS" /usr/sbin/update-initramfs -u || true
  fi
  restore_chroot_environment

  # If the live ISO boots with a casper/initrd image, replace it with the
  # rebuilt initrd so the Plymouth theme is present during live boot.
  if compgen -G "$ROOTFS/boot/initrd.img-*" > /dev/null 2>&1; then
    rebuilt_initrd="$(ls -1t "$ROOTFS"/boot/initrd.img-* 2>/dev/null | head -n1 || true)"
    if [[ -n "$rebuilt_initrd" && -f "$rebuilt_initrd" ]]; then
      while IFS= read -r -d '' iso_initrd; do
        name="$(basename -- "$iso_initrd")"
        case "$name" in
          initrd|initrd.*|initrd.img|initrd.img-*)
            echo "Updating live initrd with DexOS Plymouth theme: $name"
            cp -f -- "$rebuilt_initrd" "$iso_initrd"
            ;;
          *)
            echo "Skipping unrecognized initrd candidate: $name"
            ;;
        esac
      done < <(find "$ISO_TREE" -type f \( -name 'initrd' -o -name 'initrd.*' -o -name 'initrd.img*' \) -print0)
    fi
  fi
fi

# Brand the ISO boot menu (GRUB). This affects the live boot menu shown before
# the Linux desktop starts; it does not change the installed-system bootloader.
echo "Branding boot menu..."
while IFS= read -r -d '' grub_cfg; do
  # Keep boot behavior intact; only change visible labels/colors.
  sed -i \
    -e 's/Pop!_OS/DexOS/g' \
    -e 's/Pop!_OS/DexOS/g' \
    "$grub_cfg" || true
  if ! grep -q 'DexOS boot menu colors' "$grub_cfg"; then
    cat >> "$grub_cfg" <<'GRUB'

# DexOS boot menu colors
set color_normal=white/black
set color_highlight=black/light-cyan
set menu_color_normal=white/black
set menu_color_highlight=black/light-cyan
GRUB
  fi
done < <(find "$ISO_TREE" -type f \( -name 'grub.cfg' -o -name 'loopback.cfg' \) -print0)

# Also copy the logo where GRUB themes commonly look, if present.
if [[ -d "$ISO_TREE/boot/grub" ]]; then
  install -m 0644 "$REPO_ROOT/assets/dexos-logo.png" "$ISO_TREE/boot/grub/dexos-logo.png" || true
fi

# Add guest integrations for common desktop hypervisors. These are installed
# inside the target filesystem so they are present in both the live session
# and the system installed from this image.
case "${DEXOS_INSTALL_VM_TOOLS:-1}" in
  1)
    echo "Installing guest tools for QEMU/KVM, VMware, and VirtualBox..."
    for mount_source in /dev /proc /sys; do
      mount --bind "$mount_source" "$ROOTFS$mount_source"
      CHROOT_MOUNTS+=("$ROOTFS$mount_source")
    done

    if [[ -e "$ROOTFS/etc/resolv.conf" || -L "$ROOTFS/etc/resolv.conf" ]]; then
      cp -a -- "$ROOTFS/etc/resolv.conf" "$WORK_DIR/resolv.conf.backup"
      RESOLV_EXISTED=1
    fi
    RESOLV_TOUCHED=1
    rm -f -- "$ROOTFS/etc/resolv.conf"
    [[ -r /etc/resolv.conf ]] || fail "host has no readable /etc/resolv.conf for package downloads"
    cp -L -- /etc/resolv.conf "$ROOTFS/etc/resolv.conf"

    if [[ -e "$ROOTFS/usr/sbin/policy-rc.d" || -L "$ROOTFS/usr/sbin/policy-rc.d" ]]; then
      cp -a -- "$ROOTFS/usr/sbin/policy-rc.d" "$WORK_DIR/policy-rc.d.backup"
      POLICY_EXISTED=1
    fi
    POLICY_TOUCHED=1
    printf '%s\n' '#!/bin/sh' 'exit 101' > "$ROOTFS/usr/sbin/policy-rc.d"
    chmod 0755 "$ROOTFS/usr/sbin/policy-rc.d"

    chroot "$ROOTFS" /usr/bin/env DEBIAN_FRONTEND=noninteractive /usr/bin/apt-get update
    VM_PACKAGES=(
      qemu-guest-agent
      spice-vdagent
      open-vm-tools
      open-vm-tools-desktop
      virtualbox-guest-utils
      virtualbox-guest-x11
    )
    # Hyper-V guest daemons are available in the Ubuntu repositories used by
    # many, but not all, supported Pop!_OS releases.
    if chroot "$ROOTFS" /usr/bin/apt-cache show hyperv-daemons >/dev/null 2>&1; then
      VM_PACKAGES+=(hyperv-daemons)
    fi
    chroot "$ROOTFS" /usr/bin/env DEBIAN_FRONTEND=noninteractive \
      /usr/bin/apt-get install --yes --no-install-recommends "${VM_PACKAGES[@]}"
    chroot "$ROOTFS" /usr/bin/apt-get clean
    restore_chroot_environment
    ;;
  0)
    echo "Skipping virtual-machine guest tools (DEXOS_INSTALL_VM_TOOLS=0)."
    ;;
  *)
    fail "DEXOS_INSTALL_VM_TOOLS must be 1 (default) or 0"
    ;;
esac

# Keep the live-image size metadata and md5sum manifest consistent with the
# modified filesystem tree when those files are present in the source image.
if [[ -f "$(dirname -- "$SQUASHFS")/filesystem.size" ]]; then
  du -sx --block-size=1 "$ROOTFS" | cut -f1 \
    > "$(dirname -- "$SQUASHFS")/filesystem.size"
fi

echo "Repacking the live filesystem (XZ)..."
mksquashfs "$ROOTFS" "$SQUASHFS" -noappend -comp xz -b 1M -no-progress >/dev/null
# The expanded root filesystem is no longer needed; free space before creating
# the second ISO-sized output file on hosted CI runners.
rm -rf -- "$ROOTFS"

if [[ -f "$ISO_TREE/md5sum.txt" ]]; then
  (
    cd "$ISO_TREE"
    find . -type f ! -name md5sum.txt -print0 \
      | sort -z \
      | xargs -0 -r md5sum > md5sum.txt
  )
fi

echo "Rebuilding the ISO and replaying the original boot configuration..."
# Update the extracted filesystem tree inside the original xorriso image. The
# boot catalog and El Torito / EFI boot settings are replayed from the source.
xorriso -indev "$INPUT_ISO" -outdev "$OUTPUT" \
  -boot_image any replay \
  -update_r "$ISO_TREE" / \
  -commit >/dev/null

[[ -s "$OUTPUT" ]] || fail "xorriso did not create the output ISO"
xorriso -indev "$OUTPUT" -report_el_torito as_mkisofs >/dev/null \
  || fail "the generated ISO could not be read or has no valid El Torito boot metadata"
(
  cd "$(dirname -- "$OUTPUT")"
  sha256sum "$(basename -- "$OUTPUT")" > "$(basename -- "$OUTPUT").sha256"
)
echo "DexOS ISO ready: $OUTPUT"
echo "SHA-256: $OUTPUT.sha256"
