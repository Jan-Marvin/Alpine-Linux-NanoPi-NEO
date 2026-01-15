#!/bin/bash

# ============================================================================
# Alpine NanoPi Build Script - U-Boot & Kernel Compilation
# ============================================================================

# Configuration
IMAGE_NAME="alpine-netboot-nanopi.img"
IMAGE_SIZE=256
NETBOOT_URL="https://dl-cdn.alpinelinux.org/alpine/v3.23/releases/armv7/alpine-netboot-3.23.2-armv7.tar.gz"
UBOOTVERSION="v2026.01"
KERNELBRANCH="v6.18.5"

# Color codes for output (disabled in GitHub Actions)
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Detect if running in GitHub Actions
if [ -n "$GITHUB_ACTIONS" ]; then
    RED=''
    GREEN=''
    YELLOW=''
    NC=''
fi

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_section() {
    # GitHub Actions: Opens a collapsible group
    echo "::group::$1"
    echo -e "${YELLOW}=== $1 ===${NC}\n"
}

log_section_end() {
    # GitHub Actions: Closes the group
    echo "::endgroup::"
}

# ============================================================================
# Step 1: System Dependencies
# ============================================================================

log_section "Installing System Dependencies"

sudo apt update

# All dependencies in ONE command - sorted by category
sudo apt install -y build-essential gcc binutils-arm-linux-gnueabihf bc bison flex git wget \
    u-boot-tools device-tree-compiler dfu-util efitools coccinelle gdisk graphviz imagemagick openssl swig \
    libgnutls28-dev libguestfs-tools libncurses-dev libncurses5-dev libpython3-dev libsdl2-dev libssl-dev libc6-dev libgmp-dev libmpfr-dev libmpc-dev \
    linux-headers-generic uuid-dev lz4 lzma lzma-alone pkg-config \
    python3 python3-asteval python3-coverage python3-filelock python3-pkg-resources python3-pycryptodome python3-pyelftools python3-pytest python3-pytest-xdist python3-sphinxcontrib.apidoc python3-sphinx-rtd-theme python3-subunit python3-testtools python3-venv

log_info "Dependencies installed successfully"
log_section_end

# ============================================================================
# Step 2: U-Boot Build
# ============================================================================

log_section "Building U-Boot"

git clone git://git.denx.de/u-boot.git -b $UBOOTVERSION --depth 1 --single-branch
cd u-boot

wget https://developer.arm.com/-/media/Files/downloads/gnu/15.2.rel1/binrel/arm-gnu-toolchain-15.2.rel1-x86_64-arm-none-linux-gnueabihf.tar.xz -O arm-gnu-toolchain.tar.xz
tar -xvf arm-gnu-toolchain.tar.xz

export PATH=$(pwd)/arm-gnu-toolchain-15.2.rel1-x86_64-arm-none-linux-gnueabihf/bin:$PATH

cp ../config-u-boot.txt .config
CROSS_COMPILE=arm-none-linux-gnueabihf- make olddefconfig
CROSS_COMPILE=arm-none-linux-gnueabihf- make -j$(nproc)

log_info "U-Boot build completed"
log_section_end

# ============================================================================
# Step 3: Kernel Build
# ============================================================================

log_section "Building Kernel"

git clone --depth 1 --branch $KERNELBRANCH https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git --single-branch
cd linux

cp ../../config-kernel.txt .config
make ARCH=arm CROSS_COMPILE=arm-none-linux-gnueabihf- olddefconfig
make ARCH=arm CROSS_COMPILE=arm-none-linux-gnueabihf- -j$(nproc) zImage

log_info "Kernel build completed"
log_section_end

# ============================================================================
# Step 4: Image Creation
# ============================================================================

log_section "Creating Disk Image"

sudo dd if=/dev/zero of="$IMAGE_NAME" bs=1M count=$IMAGE_SIZE 2>/dev/null
sudo sfdisk "$IMAGE_NAME" << EOF
2048,,83,*
EOF

sudo mkdir -p img

LOOP_DEVICE=$(sudo losetup -f)
log_info "Using loop device: $LOOP_DEVICE"

sudo losetup -P "$LOOP_DEVICE" "$IMAGE_NAME"
sudo mkfs.ext4 "$LOOP_DEVICE"p1
sudo mount "$LOOP_DEVICE"p1 img

wget -q $NETBOOT_URL -O alpine-netboot.tar.gz
sudo tar --no-same-owner --no-same-permissions -xzf alpine-netboot.tar.gz -C img

log_info "Disk image created and mounted"
log_section_end

# ============================================================================
# Step 5: Boot Configuration
# ============================================================================

log_section "Configuring Boot Script"

cat > boot.cmd << 'BOOTEOF'
setenv bootargs 'console=ttyS0,115200 alpine_repo=http://dl-cdn.alpinelinux.org/alpine/v3.23/main pkgs=openssh apkovl=/dev/mmcblk0p1:/overlay.apkovl.tar.gz'
load mmc 0:1 0x42000000 /boot/vmlinuz-lts
load mmc 0:1 0x43000000 /boot/initramfs-lts
load mmc 0:1 0x44000000 /boot/dtbs-lts/sun8i-h3-nanopi-neo.dtb
bootz 0x42000000 0x43000000:0x737358 0x44000000
BOOTEOF

mkimage -C none -A arm -T script -d boot.cmd boot.scr
sudo cp boot.scr img/
sudo cp arch/arm/boot/zImage img/boot/vmlinuz-lts

log_info "Boot script configured"
log_section_end

# ============================================================================
# Step 6: Overlay Configuration
# ============================================================================

log_section "Setting up Overlay"

mkdir -p overlay/etc/ssh
sudo tee overlay/etc/ssh/sshd_config > /dev/null << 'SSHCONFIG'
Port 22
PermitRootLogin yes
PermitEmptyPasswords yes
PasswordAuthentication yes
PubkeyAuthentication yes
SSHCONFIG

mkdir -p overlay/etc/runlevels/default
ln -sf /etc/init.d/sshd overlay/etc/runlevels/default/sshd

tar czf overlay.apkovl.tar.gz -C overlay .
sudo cp overlay.apkovl.tar.gz img/

log_info "Overlay configured"
log_section_end

# ============================================================================
# Step 7: Cleanup & Finalization
# ============================================================================

log_section "Finalizing Image"

sudo umount img
sudo losetup -d $LOOP_DEVICE

sudo dd if=../u-boot-sunxi-with-spl.bin of=$IMAGE_NAME bs=1k seek=8 conv=notrunc
sudo sync
sudo xz -9 -T0 alpine-netboot-nanopi.img

log_info "Build completed successfully!"
echo -e "${GREEN}Output: $IMAGE_NAME.xz${NC}"
log_section_end
