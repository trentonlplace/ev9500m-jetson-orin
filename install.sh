#!/usr/bin/env bash
# Sony FCB-EV9500M on Jetson Orin Nano (Super) - installer
#
#   curl -fsSL https://raw.githubusercontent.com/trentonlplace/ev9500m-jetson-orin/main/install.sh | sudo bash
#   or, from a clone:  sudo ./install.sh
#
# Builds and installs the passthrough driver, the CSI + UART1 overlays, the
# camera reset service and a boot-time driver loader, then adds an "ev9500m"
# boot entry. Your existing "primary" entry is left untouched as a fallback.
# Undo with uninstall.sh.
set -euo pipefail

REPO_URL="https://github.com/trentonlplace/ev9500m-jetson-orin.git"
PREFIX=/opt/ev9500m
EXTLINUX=/boot/extlinux/extlinux.conf
LABEL=ev9500m

say()  { printf '\n\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run as root: sudo ./install.sh"

say "Checking this is a supported Jetson"
grep -q "R36" /etc/nv_tegra_release 2>/dev/null \
  || die "needs JetPack 6 (L4T R36.x). Found: $(head -1 /etc/nv_tegra_release 2>/dev/null || echo 'no /etc/nv_tegra_release')"
grep -q "REVISION: 4\." /etc/nv_tegra_release \
  || warn "tested against L4T R36.4.x only; found: $(head -1 /etc/nv_tegra_release)"
tr '\0' '\n' < /proc/device-tree/compatible | grep -qx "nvidia,p3767-0005" \
  || die "needs a Jetson Orin Nano 8GB devkit module (p3767-0005); found: $(tr '\0' ' ' < /proc/device-tree/compatible)"
[ -f "$EXTLINUX" ] || die "$EXTLINUX not found"
grep -qE '^[[:space:]]*LABEL[[:space:]]+primary[[:space:]]*$' "$EXTLINUX" \
  || die "no 'LABEL primary' entry in $EXTLINUX; refusing to edit boot config"

say "Installing build dependencies"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-upgrade build-essential device-tree-compiler gpiod \
  busybox v4l-utils git python3
# Headers pinned to the kernel already installed, so apt can't pull in a kernel upgrade.
KVER="$(dpkg-query -W -f='${Version}' nvidia-l4t-kernel 2>/dev/null)" \
  || die "nvidia-l4t-kernel package not found; is this a stock JetPack install?"
apt-get install -y -qq --no-upgrade \
  "nvidia-l4t-kernel-headers=$KVER" "nvidia-l4t-kernel-oot-headers=$KVER"
KDIR="/lib/modules/$(uname -r)/build"
[ -d "$KDIR" ] || die "kernel headers missing at $KDIR"
[ -f /usr/src/nvidia/nvidia-oot/Module.symvers ] \
  || die "/usr/src/nvidia/nvidia-oot/Module.symvers missing (nvidia-l4t-kernel-oot-headers)"

say "Getting the source"
SRC=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "$(dirname "${BASH_SOURCE[0]}")/nv_ev9500m.c" ]; then
  SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
  rm -rf "$PREFIX/src"
  mkdir -p "$PREFIX"
  git clone --depth 1 "$REPO_URL" "$PREFIX/src"
  SRC="$PREFIX/src"
fi
echo "source: $SRC"

say "Building the driver"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
cp -r "$SRC"/nv_ev9500m.c "$SRC"/Makefile "$SRC"/include "$SRC"/platform "$BUILD"/
cp "$SRC"/imx219*.h "$BUILD"/ 2>/dev/null || true
make -C "$KDIR" M="$BUILD" modules
mkdir -p "$PREFIX"
install -m 0644 "$BUILD/nv_ev9500m.ko" "$PREFIX/nv_ev9500m.ko"
DEPS="$(modinfo -F depends "$PREFIX/nv_ev9500m.ko" | tr ',' ' ')"
echo "driver depends on: ${DEPS:-none}"
printf '%s\n' $DEPS > "$PREFIX/deps"

say "Compiling device-tree overlays"
dtc -@ -q -I dts -O dtb -o /boot/tegra234-camera-ev9500m.dtbo "$SRC/tegra234-camera-ev9500m.dts"
dtc -@ -q -I dts -O dtb -o /boot/tegra234-uart1-pins.dtbo     "$SRC/deployed/tegra234-uart1-pins.dts"

say "Installing services"
install -m 0755 "$SRC/deployed/load-driver.sh" "$PREFIX/load-driver.sh"
install -m 0644 "$SRC/deployed/systemd/camera-reset.service"  /etc/systemd/system/
install -m 0644 "$SRC/deployed/systemd/ev9500m-driver.service" /etc/systemd/system/
systemctl daemon-reload
systemctl enable camera-reset.service ev9500m-driver.service

if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
  usermod -aG dialout "$SUDO_USER"
  echo "added $SUDO_USER to dialout (VISCA on /dev/ttyTHS1 without sudo)"
fi

say "Finding the base device tree"
DTB=""
mapfile -t DTBS < <(ls /boot/dtb/kernel_tegra234-p3768-0000+p3767-0005*.dtb 2>/dev/null || true)
if [ "${#DTBS[@]}" -eq 1 ]; then
  DTB="${DTBS[0]}"
else
  for d in "${DTBS[@]}"; do case "$d" in *-nv-super.dtb) DTB="$d";; esac; done
fi
[ -n "$DTB" ] || die "could not pick a base DTB in /boot/dtb (found: ${DTBS[*]:-none})"
echo "base DTB: $DTB"

say "Adding the '$LABEL' boot entry"
BACKUP="$EXTLINUX.before-ev9500m.$(date +%Y%m%d-%H%M%S)"
cp -a "$EXTLINUX" "$BACKUP"
echo "backup: $BACKUP"
python3 - "$EXTLINUX" "$LABEL" "$DTB" <<'PY'
import re, sys
path, label, dtb = sys.argv[1:4]
lines = open(path).read().splitlines()

def blocks(lines):
    """Split into (label or None, [lines]) chunks at LABEL lines."""
    out, cur, name = [], [], None
    for l in lines:
        m = re.match(r'\s*LABEL\s+(\S+)\s*$', l)
        if m:
            out.append((name, cur)); cur, name = [l], m.group(1)
        else:
            cur.append(l)
    out.append((name, cur))
    return out

chunks = [c for c in blocks(lines) if c[0] != label]
primary = next(body for name, body in chunks if name == 'primary')
def field(key):
    for l in primary:
        m = re.match(r'\s*%s\s+(.*)$' % key, l)
        if m: return m.group(1).rstrip()
    return None
linux, initrd, append = field('LINUX'), field('INITRD'), field('APPEND')
if not (linux and append):
    sys.exit("primary entry has no LINUX/APPEND line; not editing")

entry = [
    '',
    'LABEL %s' % label,
    '      MENU LABEL Sony EV9500M camera (CSI + UART1 overlays)',
    '      LINUX %s' % linux,
]
if initrd: entry.append('      INITRD %s' % initrd)
entry += [
    '      FDT %s' % dtb,
    '      APPEND %s' % append,
    '      OVERLAYS /boot/tegra234-uart1-pins.dtbo,/boot/tegra234-camera-ev9500m.dtbo',
]

out = []
for _, body in chunks:
    out.extend(body)
while out and not out[-1].strip():
    out.pop()
out.extend(entry)
text = '\n'.join(out) + '\n'
m = re.search(r'^[ \t]*DEFAULT[ \t]+(\S+)', text, re.M)
if m:
    if m.group(1) != label:
        import os
        os.makedirs('/var/lib/ev9500m', exist_ok=True)
        open('/var/lib/ev9500m/previous-default', 'w').write(m.group(1) + '\n')
    text = re.sub(r'^([ \t]*DEFAULT[ \t]+)\S+', r'\g<1>%s' % label, text, count=1, flags=re.M)
else:
    text = 'DEFAULT %s\n' % label + text
open(path, 'w').write(text)
PY

grep -q "^LABEL $LABEL" "$EXTLINUX" || die "boot entry was not written; backup is $BACKUP"

cat <<EOF

Done.

  1. Connect the conversion board to the J21 CSI connector on the serial_c side
     and plug in 12 V.
  2. Reboot:   sudo reboot
     (If the Jetson doesn't come back, pick "primary" from the boot menu on the
      HDMI console, then run uninstall.sh.)
  3. After reboot, wait ~10 s for the camera to boot, then test:
       v4l2-ctl -d /dev/video0 --set-fmt-video=width=1920,height=1080,pixelformat=UYVY \\
         --stream-mmap=5 --stream-count=5 --stream-to=/tmp/frames.raw
     5 frames = 20,736,000 bytes.

Log out and back in for the dialout group to take effect.
EOF
