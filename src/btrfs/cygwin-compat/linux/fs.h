/* Cygwin compat stub for <linux/fs.h> (windows-port branch).
 * BLK* ioctls that Cygwin actually implements come from <cygwin/fs.h>;
 * the rest are defined with Linux values and will fail with EINVAL at
 * runtime, which callers already handle as "not supported". */
#ifndef _CYGCOMPAT_LINUX_FS_H
#define _CYGCOMPAT_LINUX_FS_H

#include <cygwin/fs.h>
#include <sys/ioctl.h>

#ifndef FIGETBSZ
#define FIGETBSZ	_IO(0x00, 2)
#endif
#ifndef BLKROGET
#define BLKROGET	_IO(0x12, 94)
#endif
#ifndef BLKDISCARD
#define BLKDISCARD	_IO(0x12, 119)
#endif
#ifndef BLKSECDISCARD
#define BLKSECDISCARD	_IO(0x12, 125)
#endif
#ifndef BLKZEROOUT
#define BLKZEROOUT	_IO(0x12, 127)
#endif

#endif
