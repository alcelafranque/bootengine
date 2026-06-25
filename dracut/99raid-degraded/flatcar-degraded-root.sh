#!/bin/sh
# Last resort for a ROOT-on-RAID array (cf. flatcar/Flatcar#798).
#
# When a RAID member is missing (lost disk), mdadm's incremental assembly leaves
# the root array INACTIVE by design and waits for the missing member. The stock
# mdadm-last-resort@.timer is supposed to start it degraded after 30 s, but in
# Flatcar's early systemd-device boot flow it does not reliably fire for the root
# array, so /dev/disk/by-label/ROOT never appears and the boot hangs forever on
# "Expecting device dev-disk-by-label-ROOT.device".
#
# This runs once, after udev has done incremental assembly and only if the root
# device is still missing: it starts the inactive array(s) in degraded mode.
# It is a no-op on a nominal boot (root already present) and on systems whose
# root is not on RAID (no inactive array) — safe to always ship/enable.
set -u
rootdev="${1:-/dev/disk/by-label/ROOT}"

# Nominal boot / non-RAID root: the device is already there, nothing to do.
[ -e "$rootdev" ] && exit 0

# Let udev's incremental assembly settle first.
command -v udevadm >/dev/null 2>&1 && udevadm settle --timeout=10 >/dev/null 2>&1
[ -e "$rootdev" ] && exit 0

echo "flatcar-degraded-root: $rootdev still missing, forcing degraded assembly"
# Make sure the RAID personality is available even if udev never completed an
# assembly (mdadm normally autoloads it, but be explicit so the scan below works
# regardless of how early we run).
modprobe -q raid1 2>/dev/null || true
# Assemble + START (--run) any RAID array found by scanning member superblocks,
# even if incomplete. This is mdadm's own degraded-start path, done once.
mdadm --assemble --scan --run || true
# Belt-and-suspenders: start anything incremental left inactive.
for state in /sys/block/md*/md/array_state; do
    [ -r "$state" ] || continue
    [ "$(cat "$state" 2>/dev/null)" = "inactive" ] || continue
    md="/dev/$(basename "$(dirname "$(dirname "$state")")")"
    echo "flatcar-degraded-root: activating $md in degraded mode"
    mdadm --run "$md" || true
done
# Re-settle so the now-active array's by-label/by-uuid symlinks (and thus the
# root device unit systemd is waiting on) are created before we return.
command -v udevadm >/dev/null 2>&1 && udevadm settle --timeout=10 >/dev/null 2>&1
