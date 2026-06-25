#!/bin/bash
# -*- mode: shell-script; indent-tabs-mode: nil; sh-basic-offset: 4; -*-
# ex: ts=8 sw=4 sts=4 et filetype=sh
#
# Dracut module: activate a degraded ROOT RAID array in the initramfs so the
# system survives the loss of a mirror disk (cf. flatcar/Flatcar#798).

# Only relevant when the mdraid module is in the initramfs (root may be on RAID).
check() {
    require_binaries mdadm || return 1
    return 0
}

depends() {
    echo mdraid
    return 0
}

install() {
    inst_multiple mdadm udevadm
    inst_script "$moddir/flatcar-degraded-root.sh" /usr/bin/flatcar-degraded-root
    inst_simple "$moddir/flatcar-raid-degraded.service" \
        "$systemdsystemunitdir/flatcar-raid-degraded.service"
    # Enable via the [Install] WantedBy=initrd.target by creating the wants
    # symlink directly (robust; no dependency on a systemctl in the build env).
    mkdir -p "${initdir}${systemdsystemunitdir}/initrd.target.wants"
    ln -sf ../flatcar-raid-degraded.service \
        "${initdir}${systemdsystemunitdir}/initrd.target.wants/flatcar-raid-degraded.service"
}
