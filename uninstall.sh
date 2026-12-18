#!/usr/bin/env bash
# Undo install.sh: removes the ev9500m boot entry (DEFAULT goes back to primary),
# the services, the overlays and /opt/ev9500m. Run with sudo.
set -euo pipefail
EXTLINUX=/boot/extlinux/extlinux.conf
LABEL=ev9500m

[ "$(id -u)" -eq 0 ] || { echo "run as root: sudo ./uninstall.sh" >&2; exit 1; }

cp -a "$EXTLINUX" "$EXTLINUX.before-ev9500m-uninstall.$(date +%Y%m%d-%H%M%S)"
PREV=primary
if [ -f /var/lib/ev9500m/previous-default ]; then
  p="$(cat /var/lib/ev9500m/previous-default)"
  grep -qE "^[[:space:]]*LABEL[[:space:]]+$p[[:space:]]*$" "$EXTLINUX" && PREV="$p"
fi
python3 - "$EXTLINUX" "$LABEL" "$PREV" <<'PY'
import re, sys
path, label, prev = sys.argv[1:4]
out, skip = [], False
for l in open(path).read().splitlines():
    m = re.match(r'\s*LABEL\s+(\S+)\s*$', l)
    if m:
        skip = (m.group(1) == label)
    if not skip:
        out.append(l)
text = '\n'.join(out).rstrip() + '\n'
text = re.sub(r'^([ \t]*DEFAULT[ \t]+)%s[ \t]*$' % re.escape(label), r'\g<1>%s' % prev, text, flags=re.M)
open(path, 'w').write(text)
PY

systemctl disable --now ev9500m-driver.service camera-reset.service 2>/dev/null || true
rm -f /etc/systemd/system/ev9500m-driver.service /etc/systemd/system/camera-reset.service
systemctl daemon-reload
rmmod nv_ev9500m 2>/dev/null || true
rm -f /boot/tegra234-camera-ev9500m.dtbo /boot/tegra234-uart1-pins.dtbo
rm -rf /opt/ev9500m /var/lib/ev9500m

echo "Removed. Default boot entry is back to '$PREV'. Reboot to finish: sudo reboot"
