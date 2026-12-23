#!/bin/sh
# Tests for /dev/ringlog. They run inside the VM as root: use `make test`.
set -u
cd "$(dirname "$0")/.."

DEV=/dev/ringlog
SIZE=4096
fails=0

# check NAME EXPECTED ACTUAL
check() {
	if [ "$2" = "$3" ]; then
		echo "ok    $1"
	else
		echo "FAIL  $1: expected '$2', got '$3'"
		fails=$((fails + 1))
	fi
}

# Print the error a syscall on the device gets with an invalid user pointer.
bad_pointer() {
	python3 -c "import ctypes, os
libc = ctypes.CDLL(None, use_errno=True)
fd = os.open('$DEV', os.O_RDWR)
libc.$1(fd, ctypes.c_void_p(1), 10)
print(os.strerror(ctypes.get_errno()))"
}

# Write 100 lines of 100 copies of $1, one write() per line.
writer() {
	line=$(printf '%0100d' 0 | tr 0 "$1")
	i=0
	while [ $i -lt 100 ]; do
		echo "$line"
		i=$((i + 1))
	done >$DEV
}

dmesg -C
insmod src/ringlog.ko || exit 1
check "load creates $DEV" yes "$([ -c $DEV ] && echo yes)"

printf 'hello\n' >$DEV
printf 'world\n' >$DEV
check "read returns what was written" "hello world" "$(cat $DEV | tr '\n' ' ' | sed 's/ $//')"
check "reading does not erase" 12 "$(cat $DEV | wc -c)"

seq 1 2000 >$DEV
check "keeps only the last $SIZE bytes" $SIZE "$(cat $DEV | wc -c)"
check "newest data is at the end" 2000 "$(cat $DEV | tail -n 1)"
check "small reads return the same data" "$(cat $DEV | md5sum)" \
	"$(dd if=$DEV bs=7 2>/dev/null | md5sum)"

for w in A B C D; do writer $w & done
wait
check "concurrent writes do not mix" 0 \
	"$(cat $DEV | tail -n +2 | grep -cvxE 'A{100}|B{100}|C{100}|D{100}')"

check "write with a bad pointer fails" "Bad address" "$(bad_pointer write)"
check "read with a bad pointer fails" "Bad address" "$(bad_pointer read)"

rmmod ringlog
check "unload removes $DEV" no "$([ -e $DEV ] && echo yes || echo no)"
check "no kernel warnings" 0 "$(dmesg | grep -cE 'BUG|WARNING|Oops|Call Trace')"

if [ $fails -ne 0 ]; then
	echo "$fails test(s) failed"
	exit 1
fi
echo "all tests passed"
