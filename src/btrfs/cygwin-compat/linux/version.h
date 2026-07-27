/* Cygwin compat stub for <linux/version.h> (windows-port branch) */
#ifndef _CYGCOMPAT_LINUX_VERSION_H
#define _CYGCOMPAT_LINUX_VERSION_H
#define KERNEL_VERSION(a,b,c) (((a) << 16) + ((b) << 8) + (c))
#define LINUX_VERSION_CODE 0
#endif
