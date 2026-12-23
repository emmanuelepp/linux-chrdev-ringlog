# Out-of-tree build of the ringlog module with Kbuild.
#   make         build ringlog.ko
#   make compdb  build ringlog.ko and compile_commands.json (for clangd)
#   make clean   remove build output

obj-m := ringlog.o

KDIR ?= /lib/modules/$(shell uname -r)/build

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules

compdb:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules compile_commands.json

clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) clean

.PHONY: all compdb clean
