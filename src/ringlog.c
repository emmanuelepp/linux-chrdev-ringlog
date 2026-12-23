// SPDX-License-Identifier: GPL-2.0
#include <linux/fs.h>
#include <linux/math64.h>
#include <linux/miscdevice.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/sched.h>
#include <linux/string.h>
#include <linux/timekeeping.h>
#include <linux/uaccess.h>

#define RINGLOG_ENTRIES 64
#define RINGLOG_MSG_MAX 128

struct ringlog_entry {
	u64 time_ns;
	pid_t pid;
	char comm[TASK_COMM_LEN];
	char msg[RINGLOG_MSG_MAX];
};

static struct ringlog_entry entries[RINGLOG_ENTRIES];
static u64 next_seq;
static DEFINE_MUTEX(lock);

static ssize_t ringlog_write(struct file *file, const char __user *buf,
			     size_t count, loff_t *ppos)
{
	char msg[RINGLOG_MSG_MAX];
	size_t len = min(count, sizeof(msg) - 1);
	struct ringlog_entry *e;
	size_t i;

	if (copy_from_user(msg, buf, len))
		return -EFAULT;
	if (len && msg[len - 1] == '\n')
		len--;
	msg[len] = '\0';

	for (i = 0; i < len; i++)
		if ((unsigned char)msg[i] < ' ')
			msg[i] = ' ';

	mutex_lock(&lock);
	e = &entries[next_seq % RINGLOG_ENTRIES];
	e->time_ns = ktime_get_ns();
	e->pid = current->tgid;
	get_task_comm(e->comm, current);
	strscpy(e->msg, msg);
	next_seq++;
	mutex_unlock(&lock);

	return count;
}

static ssize_t ringlog_read(struct file *file, char __user *buf, size_t count,
			    loff_t *ppos)
{
	char line[RINGLOG_MSG_MAX + 64];
	struct ringlog_entry *e;
	u64 first, sec;
	u32 nsec;
	int len;

	mutex_lock(&lock);
	first = next_seq > RINGLOG_ENTRIES ? next_seq - RINGLOG_ENTRIES : 0;
	if (*ppos < first)
		*ppos = first;
	if (*ppos >= next_seq) {
		mutex_unlock(&lock);
		return 0;
	}
	e = &entries[*ppos % RINGLOG_ENTRIES];
	sec = div_u64_rem(e->time_ns, NSEC_PER_SEC, &nsec);
	len = scnprintf(line, sizeof(line), "[%5llu.%06u] %d %s: %s\n", sec,
			nsec / 1000, e->pid, e->comm, e->msg);
	mutex_unlock(&lock);

	if (len > count)
		return -EINVAL;
	if (copy_to_user(buf, line, len))
		return -EFAULT;
	(*ppos)++;
	return len;
}

static const struct file_operations ringlog_fops = {
	.owner = THIS_MODULE,
	.read = ringlog_read,
	.write = ringlog_write,
};

static struct miscdevice ringlog_dev = {
	.minor = MISC_DYNAMIC_MINOR,
	.name = "ringlog",
	.fops = &ringlog_fops,
};

module_misc_device(ringlog_dev);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("Emmanuel");
MODULE_DESCRIPTION("Small in-kernel log: /dev/ringlog records who wrote what");
