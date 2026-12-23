// SPDX-License-Identifier: GPL-2.0
/*
 * ringlog: a character device that keeps the last RINGLOG_SIZE bytes
 * written to /dev/ringlog. Reading returns them, oldest first.
 * When the buffer is full, new bytes overwrite the oldest ones.
 */
#include <linux/fs.h>
#include <linux/miscdevice.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/uaccess.h>

#define RINGLOG_SIZE 4096

static char ring[RINGLOG_SIZE];
static size_t head;        /* where the next byte goes */
static size_t len;         /* bytes stored, at most RINGLOG_SIZE */
static DEFINE_MUTEX(lock); /* protects ring, head and len */

static ssize_t ringlog_write(struct file *file, const char __user *buf,
                             size_t count, loff_t *ppos) {
  ssize_t ret = 0;
  size_t i;
  char c;

  mutex_lock(&lock);
  for (i = 0; i < count; i++) {
    if (get_user(c, buf + i)) {
      ret = -EFAULT;
      break;
    }
    ring[head] = c;
    head = (head + 1) % RINGLOG_SIZE;
    if (len < RINGLOG_SIZE)
      len++;
  }
  mutex_unlock(&lock);

  return i ? i : ret;
}

static ssize_t ringlog_read(struct file *file, char __user *buf, size_t count,
                            loff_t *ppos) {
  ssize_t ret = 0;
  size_t oldest, i;

  mutex_lock(&lock);
  oldest = (head + RINGLOG_SIZE - len) % RINGLOG_SIZE;
  for (i = 0; i < count && *ppos + i < len; i++) {
    if (put_user(ring[(oldest + *ppos + i) % RINGLOG_SIZE], buf + i)) {
      ret = -EFAULT;
      break;
    }
  }
  *ppos += i;
  mutex_unlock(&lock);

  return i ? i : ret;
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

/* Registers /dev/ringlog on load and removes it on unload. */
module_misc_device(ringlog_dev);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("Emmanuel");
MODULE_DESCRIPTION("In-kernel ring buffer log exposed as /dev/ringlog");
