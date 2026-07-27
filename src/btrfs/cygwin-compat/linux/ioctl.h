/* Cygwin compat stub for <linux/ioctl.h> (windows-port branch).
 * Cygwin's sys/ioctl.h only exposes Linux-style _IO* encoders behind
 * __USE_LINUX_IOCTL_DEFS; force them here. The encoded BTRFS_IOC_*
 * ioctls simply fail with ENOTTY at runtime, which callers handle. */
#ifndef _CYGCOMPAT_LINUX_IOCTL_H
#define _CYGCOMPAT_LINUX_IOCTL_H

#include <sys/ioctl.h>

#ifndef _IOWR
#undef _IO
#undef _IOR
#undef _IOW
#define _IO	_LINUX_IO
#define _IOR	_LINUX_IOR
#define _IOW	_LINUX_IOW
#define _IOWR	_LINUX_IOWR
#endif

#endif
