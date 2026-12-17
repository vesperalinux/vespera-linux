# Shared settings. Sourced by every script.
DISTRO_NAME="Vespera Linux"
DISTRO_ID=vespera
DISTRO_VERSION=0.1
# Build number shown in the boot menus, e.g. rc1, rc2 for test builds.
# Leave it empty for the final release.
DISTRO_BUILD=rc1
KERNEL_VERSION=6.18.68        # long-term support series, for newer PCs (default)
# Kernel for older, low-end PCs: the CIP "super long-term" 5.10 kernel,
# maintained by the Civil Infrastructure Platform until 2031.
KERNEL_OLD_VERSION=5.10.276-cip81
CIP_GIT=https://git.kernel.org/pub/scm/linux/kernel/git/cip/linux-cip.git
IMAGE_SIZE=4G                 # size of the bootable disk image (12-image.sh)
IMAGE_LABEL=VESPERA
# Fixed network settings, only used until the DHCP client is installed (19-hardware.sh).
NET_IP=10.0.2.15 NET_PREFIX=24 NET_GATEWAY=10.0.2.2 NET_BROADCAST=10.0.2.255 NET_DNS=10.0.2.3

# Which version to build: x86_64 (64-bit) or i586 (32-bit, for Pentium and
# AMD K6 class PCs). Choose with: VESPERA_ARCH=i586 ./script.sh
VESPERA_ARCH=${VESPERA_ARCH:-x86_64}
case $VESPERA_ARCH in
    x86_64) LFS_ROOT=/mnt/lfs;   LFS_LABEL=LFS;   LFS_TGT=x86_64-lfs-linux-gnu; ARCH_NAME=x64
            LOADER=/lib64/ld-linux-x86-64.so.2; GCC_ARCH=x86-64 ;;
    i586)   LFS_ROOT=/mnt/lfs32; LFS_LABEL=LFS32; LFS_TGT=i586-lfs-linux-gnu;   ARCH_NAME=x86
            LOADER=/lib/ld-linux.so.2;          GCC_ARCH=i586 ;;
    *) echo "VESPERA_ARCH must be x86_64 or i586" >&2; exit 1 ;;
esac
if [ -n "${IN_CHROOT:-}" ]; then LFS=; else LFS=$LFS_ROOT; fi   # inside the chroot, / is the LFS disk
TIMEZONE=${TIMEZONE:-Europe/Rome}
PAPER=A4
BOOK=https://www.linuxfromscratch.org/lfs/view/12.4
GNU_MIRROR=${GNU_MIRROR:-https://ftpmirror.gnu.org}
LFS_MIRROR=${LFS_MIRROR:-https://ftp.osuosl.org/pub/lfs/lfs-packages/12.4}
JOBS=${JOBS:-$(nproc)}        # override with: JOBS=4 ./04-cross-toolchain.sh
