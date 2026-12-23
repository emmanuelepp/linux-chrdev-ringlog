# linux-chrdev-ringlog

A small Linux character device driver: `/dev/ringlog`, a log kept inside the kernel that records who wrote each message.

```
$ echo hello > /dev/ringlog
$ python3 -c 'open("/dev/ringlog", "w").write("from python")'
$ cat /dev/ringlog
[    4.995089] 419 sh: hello
[    5.290172] 422 python3: from python
```

- Each `write()` is one entry. The kernel adds the time since boot and the PID and name of the writing process, so a program cannot lie about who it is.
- Newlines inside a message become spaces, so a message cannot fake a second entry. Messages longer than 127 bytes are cut.
- The newest 64 entries are kept; older ones are dropped.
- Each `read()` returns one entry. Every open file keeps its own position: `cat` prints the log and exits, `tail -f /dev/ringlog` keeps printing new entries.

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
make
make compdb
make check
make format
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
make test
make vm
```

Without `/dev/kvm` both still work, but slower. Load KVM with `sudo modprobe kvm_amd` (or `kvm_intel`).

To try it by hand, run `make vm` and then:

```sh
insmod src/ringlog.ko
tail -f /dev/ringlog &
echo hello > /dev/ringlog
python3 -c 'open("/dev/ringlog", "w").write("hi")'

for i in $(seq 100); do echo "msg $i" > /dev/ringlog; done
cat /dev/ringlog | wc -l

kill %1
rmmod ringlog
```
