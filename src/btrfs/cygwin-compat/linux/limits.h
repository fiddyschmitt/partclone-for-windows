/* Cygwin compat stub for <linux/limits.h> (windows-port branch) */
#ifndef _CYGCOMPAT_LINUX_LIMITS_H
#define _CYGCOMPAT_LINUX_LIMITS_H
#include <limits.h>
#ifndef XATTR_NAME_MAX
#define XATTR_NAME_MAX 255
#endif
#ifndef XATTR_SIZE_MAX
#define XATTR_SIZE_MAX 65536
#endif
#endif
