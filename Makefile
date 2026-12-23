# ringlog: out-of-tree kernel module. The module itself is described in src/Kbuild.
#   make          build src/ringlog.ko
#   make compdb   build and write src/compile_commands.json (for clangd)
#   make test     build, boot a virtme-ng VM and run tests/test.sh inside it
#   make vm       open a root shell in the VM
#   make check    run the kernel's checkpatch.pl on the source
#   make format   format the source with .clang-format (kernel style)
#   make clean    remove build output

KDIR ?= /lib/modules/$(shell uname -r)/build
SRC  := $(CURDIR)/src
FILES := src/ringlog.c

all:
	$(MAKE) -C $(KDIR) M=$(SRC) modules

compdb:
	$(MAKE) -C $(KDIR) M=$(SRC) modules compile_commands.json

test: all
	scripts/vm.sh sh tests/test.sh

vm: all
	scripts/vm.sh

check:
	$(KDIR)/scripts/checkpatch.pl --no-tree --show-types -f $(FILES)

format:
	clang-format -i $(FILES)

clean:
	$(MAKE) -C $(KDIR) M=$(SRC) clean

.PHONY: all compdb test vm check format clean
