#!/bin/bash
# Book 10.3: build and install a kernel.
# Runs inside the chroot:  ./06-chroot.sh 11-kernel.sh [lite|safe] [new|old]
#
#   lite  (default) low-RAM modular kernel: only the core, disk and file
#         system drivers are built in; other drivers are modules that load
#         only when their hardware is present. Release name <ver>-vespera-lite.
#   safe  the standard x86-64 configuration with everything built in.
#         Kept in the boot menu as a fallback. Release name <ver>-vespera.
#   new   (default) KERNEL_VERSION, for newer PCs; becomes the default boot entry.
#   old   KERNEL_OLD_VERSION (CIP 5.10), for older, low-end PCs.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot
flavor=${1:-lite}
which=${2:-new}
case $which in
    new) ver=$KERNEL_VERSION ;;
    old) ver=$KERNEL_OLD_VERSION ;;
    *)   die "usage: $0 [lite|safe] [new|old]" ;;
esac
SCRIPTS=$PWD

# Options from the book that every flavor needs.
book_options() {
    scripts/config \
        --disable WERROR \
        --enable PSI --disable PSI_DEFAULT_DISABLED \
        --disable IKHEADERS \
        --enable CGROUPS --enable MEMCG \
        --enable RELOCATABLE --enable RANDOMIZE_BASE \
        --enable STACKPROTECTOR --enable STACKPROTECTOR_STRONG \
        --disable UEVENT_HELPER \
        --enable DEVTMPFS --enable DEVTMPFS_MOUNT \
        --enable X86_X2APIC --enable PCI_MSI \
        --enable IOMMU_SUPPORT --enable IRQ_REMAP \
        --enable BLK_DEV_NVME \
        --enable ATA --enable SATA_AHCI --enable EXT4_FS \
        --enable VGA_CONSOLE --disable LOCALVERSION_AUTO \
        --enable FB --enable FRAMEBUFFER_CONSOLE --enable DRM_FBDEV_EMULATION \
        --enable RTC_HCTOSYS --set-str RTC_HCTOSYS_DEVICE rtc0 \
        --disable X86_VERBOSE_BOOTUP \
        --enable EFI --enable EFI_STUB --enable EFI_PARTITION \
        --enable SYSFB --enable FB_EFI --disable SYSFB_SIMPLEFB --enable FB_VESA
}

# Extra hardware for the lite kernels, as modules. Some exist only in one
# kernel version or only on 32-bit; the build lists those it could not use.
EXTRA_MODULES=(
    # USB sticks and memory cards: FAT32 (Rufus "ISO mode"), exFAT (Ventoy),
    # NTFS, UDF DVDs, and SD card readers.
    FAT_FS VFAT_FS NLS_CODEPAGE_437 NLS_ISO8859_1 NLS_UTF8 EXFAT_FS NTFS3_FS NTFS_FS UDF_FS
    MMC MMC_BLOCK MMC_SDHCI MMC_SDHCI_PCI MMC_SDHCI_ACPI MMC_CB710 CB710_CORE MMC_VIA_SDMMC
    MMC_TOSHIBA_PCI MISC_RTSX_PCI MISC_RTSX_USB MMC_REALTEK_PCI MMC_REALTEK_USB MMC_USHC
    # Touchpads and keyboards: PS/2 (Elantech, ALPS, Synaptics...), I2C (most
    # laptops since about 2015), multitouch and common wireless receivers.
    MOUSE_PS2 I2C_HID I2C_HID_ACPI HID_MULTITOUCH HID_LOGITECH HID_LOGITECH_DJ
    HID_LOGITECH_HIDPP HID_APPLE HID_MICROSOFT I2C_DESIGNWARE_PLATFORM I2C_DESIGNWARE_PCI
    MFD_INTEL_LPSS_PCI MFD_INTEL_LPSS_ACPI PINCTRL_SUNRISEPOINT PINCTRL_CANNONLAKE
    PINCTRL_TIGERLAKE PINCTRL_ALDERLAKE PINCTRL_METEORLAKE PINCTRL_BROXTON PINCTRL_GEMINILAKE
    # Laptop hotkeys, brightness and Wi-Fi switches.
    ACPI_WMI EEEPC_LAPTOP ASUS_WMI ASUS_NB_WMI EEEPC_WMI ASUS_LAPTOP THINKPAD_ACPI
    IDEAPAD_LAPTOP HP_WMI DELL_LAPTOP DELL_WMI DELL_SMBIOS ACER_WMI SONY_LAPTOP TOSHIBA_ACPI
    SAMSUNG_LAPTOP FUJITSU_LAPTOP MSI_LAPTOP COMPAL_LAPTOP PANASONIC_LAPTOP
    INTEL_HID_EVENT INTEL_VBTN
    # CPU speed control (saves power and heat on old laptops).
    X86_ACPI_CPUFREQ X86_POWERNOW_K6 X86_POWERNOW_K7 X86_POWERNOW_K8 X86_SPEEDSTEP_CENTRINO
    X86_SPEEDSTEP_ICH X86_SPEEDSTEP_SMI X86_P4_CLOCKMOD X86_LONGHAUL X86_GX_SUSPMOD
    # Wired network: Broadcom, newer Intel, old DEC/NatSemi/SiS/JMicron/Atheros
    # cards, and USB network adapters and phone tethering.
    TIGON3 IGC TULIP DE2104X NATSEMI SIS190 ATL2 JME
    USB_USBNET USB_RTL8150 USB_RTL8152 USB_NET_AX8817X USB_NET_AX88179_178A USB_NET_CDCETHER
    USB_NET_CDC_NCM USB_NET_CDC_SUBSET USB_NET_RNDIS_HOST USB_NET_SMSC95XX USB_NET_DM9601 USB_IPHETH
    # Wi-Fi: Centrino (Pentium M), Intel 3945/4965 (Core 2), newer Qualcomm,
    # MediaTek and Realtek chips.
    IPW2100 IPW2200 IWLEGACY IWL3945 IWL4965 ATH11K ATH11K_PCI
    MT76x2E MT7615E MT7663U MT7921E MT7925E MT7925U
    RTW88_8723DU RTW89_8852CE RTW89_8851BE RTW89_8852BTE RTW89_8922AE
    # Sound: more HD Audio codecs.
    SND_HDA_CODEC_CA0132 SND_HDA_CODEC_CA0110 SND_HDA_CODEC_SI3054 SND_HDA_CODEC_SIGMATEL
)

lite_options() {
    # Turn built-in device drivers, sound, network protocols and extra file
    # systems into modules (see kernel-modular.py for the exact rules).
    python3 "$SCRIPTS/kernel-modular.py" . > to-modules.txt
    echo "Switching $(wc -l < to-modules.txt) built-in options to modules"
    xargs -a to-modules.txt -n 200 sh -c 'args=""; for s; do args="$args --module $s"; done; scripts/config $args' _

    # Disk controllers must stay built in: without an initramfs the kernel
    # has to reach the root disk before it can load any module.
    # These cover common Intel, AMD, NVIDIA, VIA, SiS, ATI and JMicron chipsets.
    scripts/config --enable ATA_SFF --enable ATA_BMDMA --enable ATA_PIIX \
        --enable SATA_NV --enable SATA_VIA --enable SATA_SIS --enable SATA_SIL \
        --enable SATA_SIL24 --enable SATA_PROMISE --enable SATA_ULI --enable SATA_SVW \
        --enable PATA_AMD --enable PATA_VIA --enable PATA_ATIIXP --enable PATA_JMICRON \
        --enable PATA_MARVELL --enable PATA_SIS --enable PATA_OLDPIIX --enable PATA_MPIIX \
        --enable PATA_ACPI --enable ATA_GENERIC --enable VIRTIO_BLK
    # Every other PCI IDE / SATA controller too (each is about 10 KB): old
    # boards and add-in cards (ALi on Super Socket 7, Promise, HighPoint,
    # CMD, ServerWorks, Cyrix/Geode...) must find their CD and disk without
    # a module. Some exist only on 32-bit; the others are ignored there.
    local d
    for d in ALI ARTOP ATP867X CMD64X CS5520 CS5530 CS5535 CS5536 CYPRESS EFAR \
             HPT366 HPT37X HPT3X2N HPT3X3 IT8213 IT821X NETCELL NINJA32 NS87415 \
             OPTIDMA PDC2027X PDC_OLD RADISYS RDC SC1200 SERVERWORKS SIL680 \
             TOSHIBA TRIFLEX WINBOND CMD640_PCI NS87410 OPTI RZ1000; do
        scripts/config --enable PATA_$d
    done
    for d in MV QSTOR SX4 VITESSE INIC162X; do scripts/config --enable SATA_$d; done
    scripts/config --enable PDC_ADMA --enable SATA_ACARD_AHCI

    # Network cards common in Core 2 / Athlon 64 era PCs (and VirtualBox), as modules.
    scripts/config --enable NET_VENDOR_INTEL --enable NET_VENDOR_REALTEK \
        --enable NET_VENDOR_BROADCOM --enable NET_VENDOR_NVIDIA --enable NET_VENDOR_VIA \
        --enable NET_VENDOR_ATHEROS --enable NET_VENDOR_SIS --enable NET_VENDOR_AMD \
        --enable NET_VENDOR_8390 --enable NET_VENDOR_3COM --enable NET_VENDOR_MARVELL \
        --module E100 --module E1000 --module E1000E --module IGB --module R8169 \
        --module 8139CP --module 8139TOO --module TG3 --module B44 --module BNX2 \
        --module FORCEDETH --module VIA_RHINE --module VIA_VELOCITY --module ATL1 \
        --module ATL1E --module ATL1C --module ALX --module SIS900 --module PCNET32 \
        --module NE2K_PCI --module VORTEX --module SKY2 --module SKGE

    # Booting the live CD / USB stick, and compressed swap in RAM (zram), as modules.
    scripts/config --module SQUASHFS --enable SQUASHFS_ZSTD --enable SQUASHFS_XZ \
        --module OVERLAY_FS --module ISO9660_FS --enable JOLIET --enable ZISOFS \
        --module BLK_DEV_SR --module BLK_DEV_LOOP \
        --module USB_STORAGE --module USB_UAS --module USB_XHCI_HCD \
        --module USB_EHCI_HCD --module USB_OHCI_HCD --module USB_UHCI_HCD \
        --enable ZSMALLOC --module ZRAM --enable BLK_DEV_INITRD --enable RD_GZIP

    # Hardware support, all as modules (loaded only when the hardware is there).
    # Video: kernel drivers used by Xorg's modesetting, ati and nouveau drivers.
    scripts/config --module DRM_RADEON --module DRM_AMDGPU --enable DRM_AMDGPU_SI \
        --enable DRM_AMDGPU_CIK --module DRM_NOUVEAU --module DRM_I915 --module DRM_GMA500 \
        --module DRM_MGAG200 --module DRM_AST --module DRM_VMWGFX --module DRM_VBOXVIDEO \
        --module DRM_BOCHS --module DRM_CIRRUS_QEMU \
        --enable AGP --module AGP_AMD64 --module AGP_INTEL --module AGP_SIS --module AGP_VIA
    # Sound: modern (HD Audio, USB) and common old PCI cards.
    scripts/config --module SND --module SND_PCM --enable SND_PCI --enable SND_USB \
        --module SND_HDA_INTEL --module SND_HDA_GENERIC --module SND_HDA_CODEC_REALTEK \
        --module SND_HDA_CODEC_ANALOG --module SND_HDA_CODEC_SIGMATEL --module SND_HDA_CODEC_VIA \
        --module SND_HDA_CODEC_CONEXANT --module SND_HDA_CODEC_CIRRUS --module SND_HDA_CODEC_HDMI \
        --module SND_INTEL8X0 --module SND_VIA82XX --module SND_EMU10K1 --module SND_ENS1370 \
        --module SND_ENS1371 --module SND_CMIPCI --module SND_FM801 --module SND_ALS4000 \
        --module SND_CS46XX --module SND_ES1968 --module SND_MAESTRO3 --module SND_YMFPCI \
        --module SND_USB_AUDIO
    # Wi-Fi: common Intel, Atheros, Realtek, Ralink, MediaTek, Broadcom, ZyDAS cards.
    scripts/config --enable WIRELESS --enable WLAN --module CFG80211 --module MAC80211 --module RFKILL \
        --enable WLAN_VENDOR_INTEL --module IWLWIFI --module IWLDVM --module IWLMVM \
        --enable WLAN_VENDOR_ATH --module ATH9K --module ATH9K_HTC --module ATH5K \
        --module ATH10K --module ATH10K_PCI --module CARL9170 \
        --enable WLAN_VENDOR_RALINK --module RT2X00 --module RT2800PCI --module RT2800USB \
        --module RT73USB --module RT61PCI --module RT2500USB --module RT2500PCI \
        --enable WLAN_VENDOR_REALTEK --module RTL8XXXU --module RTL8180 --module RTL8187 \
        --module RTL_CARDS --module RTL8192CE --module RTL8192SE --module RTL8192DE \
        --module RTL8723AE --module RTL8723BE --module RTL8188EE --module RTL8192EE \
        --module RTL8821AE --module RTL8192CU --module RTW88 --module RTW88_8822BE \
        --module RTW88_8822CE --module RTW88_8723DE --module RTW88_8821CE --module RTW88_8822BU \
        --module RTW88_8821CU --module RTW89 --module RTW89_8852AE --module RTW89_8852BE \
        --enable WLAN_VENDOR_MEDIATEK --module MT7601U --module MT76x0U --module MT76x2U \
        --module MT7921E --module MT7921U \
        --enable WLAN_VENDOR_BROADCOM --module BRCMSMAC --module BRCMFMAC --enable BRCMFMAC_USB \
        --enable BRCMFMAC_PCIE --module B43 --module B43LEGACY \
        --enable WLAN_VENDOR_ZYDAS --module ZD1211RW

    # More hardware, from Pentium II desktops to recent laptops. All modules:
    # they cost disk space, not RAM, unless the hardware is there.
    local m
    scripts/config --enable NET_VENDOR_DEC --enable NET_TULIP --enable NET_VENDOR_NATSEMI \
        --enable NET_VENDOR_JME --enable USB_NET_DRIVERS --enable X86_PLATFORM_DEVICES \
        --enable HOTPLUG_PCI --enable WLAN_VENDOR_INTERSIL \
        --enable MOUSE_PS2_ELANTECH --enable MOUSE_PS2_SENTELIC --enable MOUSE_PS2_ALPS \
        --enable MOUSE_PS2_SYNAPTICS --enable MOUSE_PS2_CYPRESS --enable MOUSE_PS2_TRACKPOINT \
        --enable MOUSE_PS2_FOCALTECH --enable MOUSE_PS2_LOGIPS2PP --enable MMC_RICOH_MMC \
        --enable PINCTRL_AMD --enable CPU_FREQ_GOV_ONDEMAND
    for m in "${EXTRA_MODULES[@]}"; do scripts/config --module "$m"; done

    # Features that cost memory and that a small system does not need.
    scripts/config --disable FTRACE --disable KPROBES --disable PROFILING \
        --disable KEXEC --disable KEXEC_FILE --disable CRASH_DUMP \
        --disable HIBERNATION --disable SECURITY_SELINUX --disable AUDIT \
        --disable NUMA --disable KALLSYMS_ALL --disable XEN --disable HYPERV \
        --set-val NR_CPUS 8 --set-val LOG_BUF_SHIFT 15 \
        --enable MODULES --enable MODULE_UNLOAD
}

kernel_pkg() {
    # The 32-bit version: a 32-bit kernel for Pentium / AMD K6 class CPUs
    # (with TSC, no PAE: the K6 has no PAE).
    [ "$VESPERA_ARCH" = i586 ] && export ARCH=i386
    make mrproper
    make defconfig
    if [ "$VESPERA_ARCH" = i586 ]; then
        scripts/config --enable M586TSC --disable M686 --disable MPENTIUMII \
            --disable MPENTIUMIII --disable MPENTIUMM --disable MPENTIUM4 --disable MK6 \
            --disable MK7 --disable MK8 --disable MCORE2 --disable MATOM \
            --disable X86_PAE --enable HIGHMEM4G
    fi
    book_options
    if [ "$flavor" = lite ]; then
        scripts/config --set-str LOCALVERSION "-$DISTRO_ID-lite"
        lite_options
    else
        scripts/config --set-str LOCALVERSION "-$DISTRO_ID" --enable E1000
    fi
    make olddefconfig

    # Stop if any option the system depends on got switched off.
    local opt
    # FRAMEBUFFER_CONSOLE: text consoles must keep working after a graphics
    # driver (Intel, AMD, NVIDIA, VMware...) takes over the screen, e.g. after
    # logging out of the desktop.
    for opt in PSI CGROUPS MEMCG DEVTMPFS DEVTMPFS_MOUNT SATA_AHCI ATA_PIIX EXT4_FS BINFMT_SCRIPT \
               FRAMEBUFFER_CONSOLE DRM_FBDEV_EMULATION EFI EFI_STUB FB_EFI \
               BLK_DEV_SD UNIX SERIO_I8042 KEYBOARD_ATKBD VGA_CONSOLE; do
        grep -qx "CONFIG_$opt=y" .config || { echo "CONFIG_$opt is not built in"; return 1; }
    done
    if [ "$VESPERA_ARCH" = i586 ]; then
        grep -qx "CONFIG_M586TSC=y" .config || { echo "the kernel is not built for i586"; return 1; }
        grep -qx "CONFIG_X86_32=y" .config || { echo "the kernel is not 32-bit"; return 1; }
        ! grep -qx "CONFIG_X86_PAE=y" .config || { echo "PAE is on (the AMD K6 cannot run it)"; return 1; }
    fi
    if [ "$flavor" = lite ]; then
        for opt in E1000 SQUASHFS OVERLAY_FS ISO9660_FS BLK_DEV_SR BLK_DEV_LOOP USB_STORAGE ZRAM; do
            grep -qx "CONFIG_$opt=m" .config || { echo "CONFIG_$opt is not a module"; return 1; }
        done
        grep -qx "CONFIG_SQUASHFS_ZSTD=y" .config || { echo "squashfs has no zstd support"; return 1; }
        grep -qx "CONFIG_BLK_DEV_INITRD=y" .config || { echo "no initramfs support"; return 1; }
        for opt in DRM_RADEON DRM_NOUVEAU DRM_VMWGFX SND_HDA_INTEL SND_INTEL8X0 CFG80211 IWLWIFI ATH9K RT2800USB \
                   VFAT_FS EXFAT_FS UDF_FS MMC_BLOCK MMC_SDHCI_PCI MOUSE_PS2 HID_MULTITOUCH USB_USBNET TIGON3; do
            grep -qxE "CONFIG_$opt=(m|y)" .config || { echo "CONFIG_$opt is missing"; return 1; }
        done
        local missing=
        for opt in "${EXTRA_MODULES[@]}"; do
            grep -qxE "CONFIG_$opt=(m|y)" .config || missing="$missing $opt"
        done
        echo "Extra hardware not in this kernel version/architecture:${missing:- none}"
        echo "Hardware modules: video $(grep -c '^CONFIG_DRM_.*=m' .config), sound $(grep -c '^CONFIG_SND_.*=m' .config), Wi-Fi $(grep -cE '^CONFIG_(IWL|ATH|RT|RTL|RTW|MT7|BRCM|B43|ZD1211|CARL).*=m' .config)"
    fi

    make
    make modules_install
    local rel; rel=$(make -s kernelrelease)
    cp -v arch/x86/boot/bzImage /boot/vmlinuz-$rel
    cp -v System.map /boot/System.map-$rel
    cp -v .config /boot/config-$rel
    if [ "$flavor" = lite ] && [ "$which" = new ]; then ln -sfv vmlinuz-$rel /boot/vmlinuz; fi
    echo "Kernel size: $(du -h arch/x86/boot/bzImage | cut -f1), modules: $(du -sh /usr/lib/modules/$rel | cut -f1)"
}

case $flavor in lite|safe) ;; *) die "usage: $0 [lite|safe] [new|old]";; esac
step_name="10.3-kernel-$flavor-$ver"
rm -f "$LFS/logs/$step_name.done"   # always rebuild when this script is run
build "$step_name" "linux-$ver.tar.*" kernel_pkg
echo "Kernel installed. Next, on the host: ./12-image.sh"
