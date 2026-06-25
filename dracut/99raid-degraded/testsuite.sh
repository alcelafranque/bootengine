#!/bin/bash
# Unit tests for flatcar-degraded-root.sh — exercises the script's decision
# logic with mocked mdadm/udevadm/modprobe (no real RAID / VM required).

moddir=$(dirname "$0")
script="${moddir}/flatcar-degraded-root.sh"
failed=0

# Mock bin dir: mdadm/udevadm/modprobe just record their invocations.
bindir=$(mktemp -d)
calls="${bindir}/calls.log"
trap "rm -rf '${bindir}'" EXIT
for tool in mdadm udevadm modprobe; do
    cat > "${bindir}/${tool}" <<EOF
#!/bin/sh
echo "${tool} \$*" >> "${calls}"
exit 0
EOF
    chmod +x "${bindir}/${tool}"
done
export PATH="${bindir}:${PATH}"

run_test() {
    local name="$1"; shift
    : > "${calls}"
    if "$@"; then
        echo "PASSED ${name}"
    else
        echo "FAILED ${name}"
        failed=$((failed + 1))
    fi
}

# 1) Nominal / non-RAID root: the root device already exists -> must be a no-op
#    (exit 0) and must NOT touch mdadm.
test_noop_when_root_present() {
    local present; present=$(mktemp)
    sh "${script}" "${present}" || { rm -f "${present}"; return 1; }
    rm -f "${present}"
    if grep -q mdadm "${calls}"; then
        echo "  mdadm was called although the root device was present"
        return 1
    fi
    return 0
}

# 2) Degraded boot: the root device is missing -> must force a degraded
#    assembly via 'mdadm --assemble --scan --run'.
test_forces_assembly_when_root_missing() {
    local missing="/dev/disk/by-label/ROOT-does-not-exist-$$"
    sh "${script}" "${missing}" || return 1
    if ! grep -q -- "mdadm --assemble --scan --run" "${calls}"; then
        echo "  expected 'mdadm --assemble --scan --run', got:"
        sed 's/^/    /' "${calls}"
        return 1
    fi
    return 0
}

run_test noop_when_root_present        test_noop_when_root_present
run_test forces_assembly_when_root_missing test_forces_assembly_when_root_missing

if [[ "${failed}" -ne 0 ]]; then
    echo "${failed} test(s) failed!"
    exit 1
fi
