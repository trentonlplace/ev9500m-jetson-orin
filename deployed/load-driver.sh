#!/bin/sh
# Loads the EV9500M passthrough driver at boot (installed to /opt/ev9500m by install.sh).
# insmod only: the module is never registered with depmod.
#
# Crash guard: a marker file is written before insmod and removed after it
# returns. If the marker is still there at the next boot, the previous load
# never finished (kernel crash or hang), so loading is skipped from then on
# instead of crashing on every boot. Delete the marker to try again.
KO=/opt/ev9500m/nv_ev9500m.ko
MARK=/var/lib/ev9500m/load-in-progress

if grep -q '^nv_ev9500m ' /proc/modules; then
  exit 0
fi

if [ -e "$MARK" ]; then
  echo "nv_ev9500m: previous load did not finish (crash?); not loading. Remove $MARK to retry." >&2
  exit 1
fi

VERMAGIC=$(modinfo -F vermagic "$KO" | cut -d' ' -f1)
if [ "$VERMAGIC" != "$(uname -r)" ]; then
  echo "nv_ev9500m was built for kernel $VERMAGIC but this is $(uname -r); re-run install.sh" >&2
  exit 1
fi

for dep in $(cat /opt/ev9500m/deps 2>/dev/null); do
  modprobe "$dep" || echo "warning: modprobe $dep failed" >&2
done

mkdir -p "$(dirname "$MARK")"
touch "$MARK"; sync
insmod "$KO"; rc=$?
rm -f "$MARK"; sync
exit $rc
