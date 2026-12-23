#!/bin/sh
# Boot the running kernel in a virtme-ng VM, as root, from the repo directory.
#   scripts/vm.sh           interactive shell (leave with exit)
#   scripts/vm.sh CMD...    run CMD inside the VM; exits with CMD's status
set -eu
cd "$(dirname "$0")/.."

# vng needs a readable kernel image and an absolute path to find the modules.
KIMG="$PWD/vm/vmlinuz-$(uname -r)"
if [ ! -r "$KIMG" ]; then
	echo "Missing $KIMG. Copy it once with:" >&2
	echo "  mkdir -p vm && sudo cp /boot/vmlinuz-$(uname -r) vm/ && sudo chmod 644 vm/vmlinuz-*" >&2
	exit 1
fi

# Without /dev/kvm the VM still works, through slower emulation.
KVM=
if [ ! -w /dev/kvm ]; then
	echo "note: /dev/kvm is not available, using slow emulation" >&2
	KVM=--disable-kvm
fi

if [ $# -eq 0 ]; then
	exec vng $KVM --user root -r "$KIMG"
fi
exec vng $KVM --user root -r "$KIMG" --exec "$*"
