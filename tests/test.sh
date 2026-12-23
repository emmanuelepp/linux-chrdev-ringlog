#!/bin/sh
# Tests for /dev/ringlog. They run inside the VM as root: use `make test`.
set -u
cd "$(dirname "$0")/.."

DEV=/dev/ringlog
ENTRIES=64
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

# Run a few lines of Python with `fd` open on the device.
py() {
	python3 -c "import ctypes, errno, os
fd = os.open('$DEV', os.O_RDWR)
$1"
}

# Message part of the newest entry (what follows "name: ").
last_msg() {
	cat $DEV | tail -n 1 | sed 's/^[^:]*: //'
}

dmesg -C
insmod src/ringlog.ko || exit 1
check "load creates $DEV" yes "$([ -c $DEV ] && echo yes)"
check "starts empty" "" "$(cat $DEV)"

echo hello >$DEV
check "entry looks like '[time] pid name: message'" 1 \
	"$(cat $DEV | grep -cE '^\[ *[0-9]+\.[0-9]{6}\] [0-9]+ [^ ]+: hello$')"
check "reading does not erase" "$(cat $DEV)" "$(cat $DEV)"

check "records the writer's PID and name" "from python" "$(py "
os.write(fd, b'from python')
pid = os.getpid()
for line in open('$DEV'):
	if line.split()[2:4] == [str(pid), 'python3:']:
		print(line.split(': ', 1)[1].strip())")"

i=1
while [ $i -le 100 ]; do
	echo "msg $i" >$DEV
	i=$((i + 1))
done
check "keeps only the last $ENTRIES entries" $ENTRIES "$(cat $DEV | wc -l)"
check "oldest kept entry is msg 37" "msg 37" "$(cat $DEV | head -n 1 | sed 's/^[^:]*: //')"
check "newest entry is msg 100" "msg 100" "$(last_msg)"

check "each reader keeps its own position" "new entry|end" "$(py "
while os.read(fd, 4096):
	pass
os.write(fd, b'new entry')
first = os.read(fd, 4096).decode().split(': ', 1)[1].strip()
print(first + '|' + ('end' if os.read(fd, 4096) == b'' else 'more'))")"

printf 'one\n[ 0.000000] 1 init: fake\n' >$DEV
check "newlines cannot fake an entry" "one [ 0.000000] 1 init: fake" "$(last_msg)"

printf '%0200d' 0 >$DEV
check "long messages are cut to 127 bytes" 127 "$(last_msg | tr -d '\n' | wc -c)"

check "a read too small for one entry fails" "Invalid argument" "$(py "
try:
	os.read(fd, 5)
except OSError as e:
	print(e.strerror)")"
check "write with a bad pointer fails" "Bad address" "$(py "
libc = ctypes.CDLL(None, use_errno=True)
libc.write(fd, ctypes.c_void_p(1), 10)
print(os.strerror(ctypes.get_errno()))")"
check "read with a bad pointer fails" "Bad address" "$(py "
libc = ctypes.CDLL(None, use_errno=True)
libc.read(fd, ctypes.c_void_p(1), 4096)
print(os.strerror(ctypes.get_errno()))")"

rmmod ringlog
check "unload removes $DEV" no "$([ -e $DEV ] && echo yes || echo no)"
check "no kernel warnings" 0 "$(dmesg | grep -cE 'BUG|WARNING|Oops|Call Trace')"

if [ $fails -ne 0 ]; then
	echo "$fails test(s) failed"
	exit 1
fi
echo "all tests passed"
