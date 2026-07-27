/* Cygwin compat stub for <linux/types.h> (windows-port branch) */
#ifndef _CYGCOMPAT_LINUX_TYPES_H
#define _CYGCOMPAT_LINUX_TYPES_H

#include <asm/types.h>
#include <stdint.h>
#include <sys/types.h>

typedef __u16	__le16;
typedef __u16	__be16;
typedef __u32	__le32;
typedef __u32	__be32;
typedef __u64	__le64;
typedef __u64	__be64;

typedef __u16	__sum16;
typedef __u32	__wsum;

#ifndef __bitwise
#define __bitwise
#endif
#ifndef __force
#define __force
#endif

typedef long		__kernel_long_t;
typedef unsigned long	__kernel_ulong_t;

#endif
