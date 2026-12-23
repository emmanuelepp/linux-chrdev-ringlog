# linux-chrdev-ringlog

A minimal Linux character device driver: `/dev/ringlog`, an in-kernel ring buffer log.

- Writing to `/dev/ringlog` stores the bytes in a 4096-byte buffer inside the kernel.
- Reading returns what is stored, oldest byte first. Reading does not erase it.
- When the buffer is full, new bytes overwrite the oldest ones.

## Layout

```
src/ringlog.c     the driver
src/Kbuild        tells Kbuild which module to build
tests/test.sh     tests, run inside the VM
scripts/vm.sh     boots the VM with virtme-ng
Makefile          entry point for everything below
```

## Build

You need the headers for your running kernel:

```sh
sudo apt install build-essential linux-headers-$(uname -r)
make            # builds src/ringlog.ko
make compdb     # also writes src/compile_commands.json for clangd
make check      # kernel style check with checkpatch.pl
make format     # formats the code in kernel style (.clang-format)
make clean
```

## Test in a VM

Test kernel modules in a VM: a bug in a module can crash the whole machine.
This uses [virtme-ng](https://github.com/arighi/virtme-ng) to boot your own kernel in seconds.

On Ubuntu, `/boot/vmlinuz-*` is readable only by root, so copy it once:

```sh
mkdir -p vm && sudo cp /boot/vmlinuz-$(uname -r) vm/ && sudo chmod 644 vm/vmlinuz-*
```

Then:

```sh
make test       # builds, boots the VM, runs tests/test.sh and exits
make vm         # opens a root shell in the VM, in this directory
```

Without `/dev/kvm` both still work, but slower. Load KVM with `sudo modprobe kvm_amd` (or `kvm_intel`).

To try it by hand, run `make vm` and then:

```sh
insmod src/ringlog.ko
echo hello > /dev/ringlog
echo world > /dev/ringlog
cat /dev/ringlog                # prints hello and world

seq 1 2000 > /dev/ringlog       # about 8.9 KB
cat /dev/ringlog | wc -c        # 4096: only the newest bytes are kept
cat /dev/ringlog | tail -2      # 1999, 2000

rmmod ringlog
```
