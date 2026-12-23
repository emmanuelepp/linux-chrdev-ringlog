# linux-chrdev-ringlog

A minimal Linux character device driver: `/dev/ringlog`, an in-kernel ring buffer log.

- Writing to `/dev/ringlog` stores the bytes in a 4096-byte buffer inside the kernel.
- Reading returns what is stored, oldest byte first. Reading does not erase it.
- When the buffer is full, new bytes overwrite the oldest ones.

## Build

You need the headers for your running kernel:

```sh
sudo apt install build-essential linux-headers-$(uname -r)
make            # builds ringlog.ko
make compdb     # also writes compile_commands.json for clangd
make clean
```

## Try it in a VM

Test kernel modules in a VM: a bug in a module can crash the whole machine.
This uses [virtme-ng](https://github.com/arighi/virtme-ng) to boot your own kernel in seconds.

On Ubuntu, `/boot/vmlinuz-*` is readable only by root, so copy it once.
Pass `vng` an absolute path, or it will not find the kernel modules:

```sh
mkdir -p vm && sudo cp /boot/vmlinuz-$(uname -r) vm/ && sudo chmod 644 vm/vmlinuz-*
vng --user root -r "$PWD/vm/vmlinuz-$(uname -r)"
```

Inside the VM:

```sh
insmod ringlog.ko
echo hello > /dev/ringlog
echo world > /dev/ringlog
cat /dev/ringlog                # prints hello and world

seq 1 2000 > /dev/ringlog       # about 8.9 KB
cat /dev/ringlog | wc -c        # 4096: only the newest bytes are kept
cat /dev/ringlog | tail -2      # 1999, 2000

rmmod ringlog
```

## How it works

All the code is in [`ringlog.c`](ringlog.c):

- It is a *misc device*: `module_misc_device()` creates `/dev/ringlog` on load and removes it on unload.
- The log is a fixed array plus two counters: `head` (where the next byte goes) and `len` (bytes stored).
- `write()` copies bytes in with `get_user()`, moving `head` and wrapping at the end of the array.
- `read()` starts at the oldest byte and copies out with `put_user()`. The file offset tracks how much was read, so `cat` stops at the end.
- A mutex makes each `write()` and `read()` happen as a whole, so concurrent writers do not mix bytes within one write.
