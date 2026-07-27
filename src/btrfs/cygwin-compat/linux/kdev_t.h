/* Cygwin compat stub for <linux/kdev_t.h> (windows-port branch) */
#ifndef _CYGCOMPAT_LINUX_KDEV_T_H
#define _CYGCOMPAT_LINUX_KDEV_T_H
#define MAJOR(dev)	((dev) >> 8)
#define MINOR(dev)	((dev) & 0xff)
#define MKDEV(ma,mi)	(((ma) << 8) | (mi))
#endif
