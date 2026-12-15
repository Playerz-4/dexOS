# DexOS

**A Pop!_OS-based Linux project with a distinct DexOS identity.**

DexOS is intended to grow into a personalized desktop experience—with its own
visual language, curated apps, and interface choices—while building on the
hardware support, installer, and package foundations of Pop!_OS.

> **Project status: early prototype.** The build in this repository remasters
> Pop!_OS and installs an Ubuntu GNOME session with the left-side Ubuntu Dock as
> the default desktop, while retaining the Pop!_OS session as an alternate. It
> also adds DexOS release labels, the logo, wallpapers, and a GRUB background,
> plus the browser-based Dexium Desktop preview. It does not yet ship a custom
> native app suite; system app icons come from Ubuntu's Yaru/GNOME icon theme.

## What DexOS is aiming for

- **A familiar, capable Linux base.** Keep Pop!_OS's installer, kernel,
  hardware enablement, and package repositories as the foundation.
- **A recognizable desktop.** Develop a coherent DexOS look and feel, including
  colors, icons, wallpapers, desktop defaults, and a more tailored daily
  workflow.
- **A useful app experience.** Curate and integrate a focused set of desktop
  apps rather than changing the base system indiscriminately.
- **A maintainable system.** Preserve upstream distro identifiers and update
  paths wherever possible, and make DexOS-specific changes explicit.

These are project goals, not features all implemented by the current ISO
builder. See [Roadmap](#roadmap) for the current scope.

## What the current build changes

The remaster script takes a Pop!_OS AMD64 ISO and modifies the live filesystem
and ISO contents to:

- set the human-readable `NAME` and `PRETTY_NAME` in `/etc/os-release` to DexOS;
- add `/etc/dexos-release` with DexOS release identification;
- install the transparent DexOS logo, desktop wallpapers, and the supplied
  GRUB background in shared system asset directories;
- install `ubuntu-desktop-minimal` and make the Ubuntu GNOME session the GDM
  default, with Ubuntu Dock on the left and Yaru app icons; keep the original
  Pop!_OS session available at login;
- package the Dexium browser preview at `/usr/share/dexos/dexium/` and add a
  **Dexium Desktop Preview** entry to the applications menu; its GNOME app icons
  are confined to that browser preview, while the OS uses Ubuntu's system icon
  theme;
- install guest integrations for QEMU/KVM, VMware, and VirtualBox, plus
  Hyper-V daemons when they are available in the selected Pop!_OS repositories;
  and
- set the midnight wallpaper as the default GNOME background when its schema is
  available.

The upstream distribution `ID` and version identifiers, installer, kernel,
package repositories, and original Pop!_OS session are retained. Ubuntu GNOME
and the VM guest integrations are added to the live and installed system.
Package installation requires network access to the base image's configured
repositories. Set `DEXOS_INSTALL_GNOME=0` or `DEXOS_INSTALL_VM_TOOLS=0` to skip
those respective package groups.

### Virtual machine guest integrations

| Guest platform | Packages added by the build | Typical integration |
| --- | --- | --- |
| QEMU/KVM | `qemu-guest-agent`, `spice-vdagent` | Guest agent communication, SPICE clipboard and display integration. |
| VMware | `open-vm-tools`, `open-vm-tools-desktop` | Guest services, display resizing, clipboard and desktop integration. |
| VirtualBox | `virtualbox-guest-utils`, `virtualbox-guest-x11` | Guest services and desktop/display integration. |
| Hyper-V | `hyperv-daemons` when available | Hyper-V key/value and shutdown services. |

These packages make DexOS a better **guest** in those virtual machines; they do
not install hypervisors for hosting virtual machines. The host still needs to
expose the matching guest-agent channel or device, and some features may depend
on the hypervisor's settings and version. This build does not yet include a
virtual-machine manager for creating or managing VMs from DexOS.

## Build an ISO with GitHub Actions

1. Open **Actions → Build DexOS ISO → Run workflow** in the repository.
2. Click **Run workflow**—no ISO URL or checksum input is needed.
3. The workflow reads the current release from System76's official download
   page, fetches that release's generic AMD64 build metadata from System76's
   official API, and verifies the ISO against the API's SHA-256 before remastering.
4. Download the `dexos-popos-iso` artifact. It contains the DexOS ISO, its
   automatically generated `.sha256`, and `dexos-build-info.txt` with the base
   ISO URL and verified checksum.

The workflow chooses the current generic Intel/AMD image automatically, so a
new run follows the latest release listed by System76. The build info records
exactly which base image was used.

## Build locally

Requirements:

- Linux x86-64 host with `curl`, `squashfs-tools`, `xorriso`, and standard GNU
  utilities installed;
- root access, so the unpacked filesystem keeps its ownership and permissions;
- at least **30 GB of free disk space** for the source ISO, Ubuntu GNOME package
  install, unpacked filesystem, and build intermediates; and
- a Pop!_OS AMD64 ISO containing `casper/filesystem.squashfs` or
  `live/filesystem.squashfs`.

Using a local ISO:

```bash
sudo scripts/build-dexos.sh /path/to/pop-os.iso dist/dexos-popos.iso
```

Or pass an HTTPS ISO URL:

```bash
sudo scripts/build-dexos.sh \
  'https://example.invalid/path/to/pop-os.iso' \
  dist/dexos-popos.iso
```

To verify the input first, set `POP_OS_ISO_SHA256` to the expected checksum:

```bash
sudo env POP_OS_ISO_SHA256='<expected-sha256>' \
  scripts/build-dexos.sh /path/to/pop-os.iso dist/dexos-popos.iso
```

The resulting ISO and its checksum are written to `dist/`. Generated ISO files
are ignored by Git. Ubuntu GNOME and guest-tool packages install by default and
need network access from the chroot to the base image's configured repositories.
To skip either group, set `DEXOS_INSTALL_GNOME=0` or
`DEXOS_INSTALL_VM_TOOLS=0`. To build offline, set both to `0` before running
the script.

## Branding assets

| Asset | Purpose |
| --- | --- |
| `assets/dexos-logo.png` | Transparent DexOS logo used in the remastered system. |
| `assets/dexos-wallpaper-midnight.png` | Dark blue hex-pattern desktop wallpaper. |
| `assets/dexos-wallpaper-aurora.png` | Blue aurora desktop wallpaper. |
| `assets/dexos-wallpaper-dev-pirate.png` | Flat-design Dev the macaque wallpaper sailing the internet as a pirate. |
| `assets/dexos-wallpaper-dev-jungle.png` | Dev exploring a jungle canopy and treehouse. |
| `assets/dexos-wallpaper-dev-city.png` | Dev looking over a quiet, futuristic city rooftop. |
| `assets/dexos-wallpaper-dev-mountains.png` | Dev at a mountain campsite beneath a starry sky. |
| `assets/dexos-grub-background.png` | User-supplied starry forest artwork used as the GRUB background. |

The build installs the logo at `/usr/share/dexos/dexos-logo.png` and
`/usr/share/pixmaps/dexos.png`. Wallpapers and the GRUB background are installed
under `/usr/share/backgrounds/dexos/`. For GRUB-based systems, the build sets
`GRUB_BACKGROUND` and `GRUB_GFXMODE=auto`; regenerate GRUB's menu (for example,
with `sudo update-grub`) for the setting to take effect. Pop!_OS's standard UEFI
boot uses systemd-boot, so this GRUB background does not change that menu.

## Repository layout

```text
.github/workflows/build-dexos.yml  Manual GitHub Actions ISO build
assets/                            DexOS logo, wallpapers, boot image, and icons
assets/app-icons/                  GNOME app artwork plus Firefox icon
designs/                           Static Dexium Desktop concepts
index.html, styles.css, app.js      Interactive Dexium browser prototype
scripts/build-dexos.sh             ISO remaster script
README.md                          Project and build documentation
```

## Dexium Desktop prototype

The repository includes an interactive browser prototype of the selected
Flow Dock direction. The dock has **separate Start-menu and Dynamic Search
buttons**: Start shows categorized apps, recent items, and user/power controls;
Dynamic Search filters pinned apps and notifications and offers web-provider
selection. The quick-settings panel is also interactive. When built into an ISO,
the preview is available as **Dexium Desktop Preview** from the standard
applications menu. This launches the prototype in Firefox; the installed system
defaults to the Ubuntu GNOME session, with the original Pop!_OS session retained
as an alternate at login.

Run it from the repository root with Python 3:

```bash
python3 -m http.server 4173 --bind 0.0.0.0
```

Then open `http://localhost:4173`. Click the DexOS-logo button in the dock (or
press **Alt+F1**) to open Start. The separate magnifying-glass button (or
**Ctrl+Space**) opens Dynamic Search; **Escape** closes either panel. Search
filters the sample pinned apps and notifications as you type. Choose Google,
Bing, or DuckDuckGo to open a live web search in a new tab in the current
browser (Firefox when it is the system default). The prototype cannot launch
installed Linux apps or control native power/lock actions yet; those controls
are simulated.

## Dexium Desktop concepts

These images are design explorations; the Flow Dock dynamic-search concept now
has a matching interactive browser prototype, but neither image represents a
finished native desktop environment.

- **Flow Dock — selected direction:** floating pill-shaped taskbar with a
  magnifying-glass launcher that opens dynamic search. The search panel brings
  pinned apps, notifications, and web results together; users can choose Google,
  Bing, or DuckDuckGo and open results in Firefox.
  ![Dexium Desktop Flow Dock with dynamic search](designs/dexium-desktop-concept-01-flow-dock.png)
- **Command Panel — alternate concept:** slim full-width taskbar with a centered
  launcher and separate quick-settings panel.
  ![Dexium Desktop Command Panel concept](designs/dexium-desktop-concept-02-command-panel.png)

## Roadmap

- [x] Establish the Pop!_OS ISO remaster workflow.
- [x] Add DexOS name metadata, logo, and initial wallpapers.
- [x] Build a browser prototype of Flow Dock with independent Start and Dynamic Search controls.
- [ ] Integrate the Dexium interface with the native session, app launching, notifications, and system actions.
- [ ] Define and implement DexOS desktop defaults and visual theme.
- [ ] Decide which desktop components and upstream Pop!_OS workflows to retain,
      configure, or replace.
- [ ] Select and document a tested default application set.
- [ ] Add automated ISO validation and virtual-machine boot testing.
- [ ] Publish versioned releases with recorded base-ISO checksums.

## Notes

This project customizes an upstream Pop!_OS image; it does not yet build a new
Linux distribution from source. Test generated ISOs in a virtual machine before
installing them on physical hardware. Pop!_OS and related marks remain the
property of their respective owners; DexOS is an independent project and is not
an official System76 product.
