# Vespera Linux

Vespera Linux is a lightweight independent Linux distribution for old and modern PCs, built from source.

Developed by Alessandro De Luca and Marco De Luca.
Website: https://vesperalinux.com - Contact: info@vesperalinux.com

## Build scripts

These scripts build Vespera Linux from source, following Linux From
Scratch 12.4 (SysVinit) and, for the desktop and hardware support, Beyond
Linux From Scratch 12.4. They run on a Debian virtual machine and produce
live/install ISOs for two versions:

| Version | CPU | File |
|---|---|---|
| 64-bit | x86-64 (Athlon 64, Pentium 4 with EM64T, Core 2 and newer) | `vespera-<ver>-x64.iso` |
| 32-bit | i586 (Pentium, Pentium II/III, AMD K6 and newer) | `vespera-<ver>-x86.iso` |

Each ISO has two kernels in its boot menu: Linux 6.18 (newer PCs) and the
CIP Linux 5.10 (older and low-end PCs). The "Dev" edition also contains
the compiler and development tools.

The build commands come from the [LFS book](https://www.linuxfromscratch.org/lfs/view/12.4/)
and the [BLFS book](https://www.linuxfromscratch.org/blfs/view/12.4/).

## Build machine (VirtualBox)

- Debian amd64 (current stable), 20 GB or more for Debian itself.
- An empty disk for the 64-bit system (50 GB or more), and another for the
  32-bit system (40 GB or more).
- 8 GB RAM, 8 CPUs.
- Network: NAT, with a port forwarding rule: host port 2222 to guest port 22.

## 64-bit version (run as root, in this folder)

    ./00-host.sh                       # build tools for Debian
    ./01-disk.sh /dev/sdb              # the empty disk (check with lsblk)
    ./02-sources.sh                    # LFS sources
    ./03-prepare.sh
    su - lfs -c /home/lfs/lfs-scripts/04-cross-toolchain.sh
    su - lfs -c /home/lfs/lfs-scripts/05-temp-tools.sh
    ./06-chroot.sh 07-chroot-tools.sh
    ./06-chroot.sh 08-system.sh
    ./09-kernel-source.sh              # Linux 6.18 and CIP 5.10
    ./06-chroot.sh 10-config.sh        # boot scripts, settings, branding
    ./06-chroot.sh 11-kernel.sh lite old
    ./06-chroot.sh 11-kernel.sh lite new
    ./15-desktop-sources.sh
    ./06-chroot.sh 16-desktop.sh       # Xorg, JWM, xterm, Xfe, Dillo
    ./18-hardware-sources.sh
    ./06-chroot.sh 19-hardware.sh      # network, sound, Wi-Fi, video, firmware
    ./06-chroot.sh 20-users.sh         # sudo, user account defaults
    ./21-apps-sources.sh
    ./06-chroot.sh 21-apps.sh          # PDF, calculator, music, archives, SSH
    ./22-browser-sources.sh            # 64-bit only: Pale Moon + GTK2 libraries
    ./06-chroot.sh 22-browser.sh
    ./23-uefi-sources.sh
    ./06-chroot.sh 23-uefi.sh          # GRUB for UEFI, dosfstools
    ./06-chroot.sh 17-tweaks.sh        # small Vespera changes (ping, PATH)
    ./13-iso.sh normal                 # vespera-<ver>-x64.iso
    ./13-iso.sh dev                    # vespera-dev-<ver>-x64.iso
    ./14-source.sh                     # source bundle for the release

`12-image.sh` makes a plain bootable disk image instead of an ISO, which
is handy for quick tests.

## 32-bit version

Build the 64-bit version's sources first (steps 02, 09, 15, 18, 21 and 23): the
32-bit build uses the same downloaded files. Then set `VESPERA_ARCH=i586`
and run the same steps on a second empty disk:

    export VESPERA_ARCH=i586
    ./01-disk.sh /dev/sdc
    ./03-prepare.sh
    su - lfs -c "VESPERA_ARCH=i586 /home/lfs/lfs-scripts/04-cross-toolchain.sh"
    su - lfs -c "VESPERA_ARCH=i586 /home/lfs/lfs-scripts/05-temp-tools.sh"
    ./06-chroot.sh 07-chroot-tools.sh
    ... the same steps as above, from 08-system.sh to 13-iso.sh

Everything is built for i586, not i686: the AMD K6 has no CMOV
instruction, which i686 code may use. The kernel is built for "Pentium
with TSC" and without PAE.

## Differences from the books

- Test suites are skipped, so Tcl, Expect and DejaGNU are not built.
- GMP and libffi are built for any CPU of the target, not tuned to the build PC.
- Only English and Italian locales; no extra HTML documentation.
- Python is built without profile-guided optimisation (faster build).
- Kernels are "modular": only the core, disk and file-system drivers are
  built in; everything else is a module loaded only when the hardware is
  there. This saves about 20 MB of RAM.
- Xorg is built without Mesa (no 3D), which keeps it small.
- libinput 1.29.0 gets a one-line fix: it gave its input event buffers half
  the memory they need on 32-bit systems, and Xorg crashed at the first key
  press. 64-bit systems were not affected.
- JWM is built without Pango, so its menus use the X server's own "fixed"
  font instead of DejaVu (Pango and its libraries would cost several MB of
  RAM).
- All PCI IDE/SATA controller drivers are built into the kernels (each is
  about 10 KB), so old boards and add-in cards find their disks and CD drives.
- From xf86-video-ati only the small "ati" driver is installed: it hands
  Rage 128 and Mach64 cards to the r128 and mach64 drivers. The radeon X
  driver needs Mesa; Radeon cards use the kernel driver with "modesetting".
  The s3 and openchrome X drivers are not built (they need parts of the X
  server and Mesa that Vespera leaves out); those cards use VESA.
- BLFS 12.4 no longer has Info-ZIP UnZip: `unzip` is libarchive's bsdunzip.
- OpenSSH is installed for its client; the SSH server is not started and
  has no host keys until you create them (`ssh-keygen -A`).
- Only the firmware needed by the included drivers is installed.
- The ISOs start on BIOS and UEFI PCs (64-bit UEFI for the 64-bit version,
  32-bit UEFI for the 32-bit one), from CD/DVD or from a USB stick made with
  Rufus (ISO or DD mode), Etcher, Ventoy or dd. Secure Boot must be off.
- The 64-bit version includes Pale Moon, unmodified (signature checked). It
  is the SSE2 GTK2 build from ftp2.palemoon.org (by Nuck-TH, listed on
  palemoon.org's contributed builds page): the standard build needs a CPU
  with AVX, which Atom, Core 2, Pentium 4 and Athlon 64 do not have. "Web
  browser" starts it on PCs with about 224 MB of RAM or more, and Dillo
  otherwise. Pale Moon has no 32-bit Linux version, so the 32-bit version
  uses Dillo.
- `ping` stops after 4 replies unless you give a limit (`ping -c 20 host`).

## If something fails

The script prints the end of the log; full logs are in `/mnt/lfs/logs`
(or `/mnt/lfs32/logs`). Re-running skips the steps that already succeeded.
After a reboot, run `./03-prepare.sh` again before 04 or 05.

## Third-party software

Pale Moon (64-bit version only) is included as the published binary, not
built by these scripts. Its source code is at
https://repo.palemoon.org/MoonchildProductions/Pale-Moon
The other programs are built from the source packages listed in the
download scripts; each keeps its own licence.

## After downloading from GitHub

If the scripts are not executable, run:
`chmod +x *.sh iso/init iso/vespera-install desktop/vespera-keyboard`

## License

Copyright (C) 2026 Alessandro De Luca

The Vespera Linux build scripts are free software: you can redistribute them
and/or modify them under the terms of the GNU General Public License,
version 3 or (at your option) any later version. See the LICENSE file.
They come with no warranty.

The build commands follow the Linux From Scratch and Beyond Linux From
Scratch books, whose commands are under the MIT license. The programs that
the scripts download and build keep their own licenses.
