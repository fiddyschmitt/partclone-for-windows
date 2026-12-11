#!/bin/bash
# ci/test.sh — functional smoke tests, run under Cygwin after ci/build.sh.
#
# Uses the binaries in src/.libs (linked against the installed Cygwin) —
# the packaged dist binaries carry their own cygwin1.dll and must NOT be
# spawned from inside a Cygwin shell; they are exercised separately by
# ci/test-dist.ps1 from PowerShell.

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/src/.libs"
T="$ROOT/out/test"
rm -rf "$T"; mkdir -p "$T"; cd "$T"

pass=0
ok() { echo "PASS: $1"; pass=$((pass+1)); }

echo "=== ext4 round-trip with payload ==="
truncate -s 128M ext4.fs
/usr/sbin/mke2fs -q -t ext4 -F ext4.fs
dd if=/dev/urandom of=payload.bin bs=1M count=5 status=none
/usr/sbin/debugfs -w -R "write payload.bin payload" ext4.fs >/dev/null 2>&1
"$S/partclone.extfs.exe" -c -s ext4.fs -O ext4.img -F -B -L ext4_c.log 2>&1 | tail -1
"$S/partclone.extfs.exe" -r -s ext4.img -O ext4.rest.fs -C -F -B -L ext4_r.log 2>&1 | tail -1
/usr/sbin/e2fsck -fn ext4.rest.fs >/dev/null
/usr/sbin/debugfs -R "dump payload payload.out" ext4.rest.fs >/dev/null 2>&1
cmp payload.bin payload.out
ok "ext4 clone/restore, fsck clean, payload identical"

echo "=== image verification (chkimg) ==="
"$S/partclone.chkimg.exe" -s ext4.img -B -L chk.log 2>&1 | tail -1
ok "chkimg"

echo "=== NTFS round-trip with payload (mkntfs/ntfscp/ntfscat) ==="
truncate -s 64M ntfs.fs
/usr/local/sbin/mkntfs -F -q ntfs.fs 2>/dev/null
/usr/local/sbin/ntfscp -f ntfs.fs payload.bin /payload.bin
"$S/partclone.ntfs.exe" -c -s ntfs.fs -O ntfs.img -F -B -L ntfs_c.log 2>&1 | tail -1
"$S/partclone.ntfs.exe" -r -s ntfs.img -O ntfs.rest.fs -C -F -B -L ntfs_r.log 2>&1 | tail -1
/usr/local/bin/ntfscat ntfs.rest.fs /payload.bin > payload.ntfs.out
cmp payload.bin payload.ntfs.out
ok "NTFS clone/restore, payload identical"

echo "=== NTFS volume with a partial last block (-b copy, -W restore) ==="
# The volume ends 1536 bytes into a 4 KiB block that holds the backup boot
# sector. 0.3.53's -b copy aborted there with "source read ERROR" (fixed in
# 0.3.56). No -F, so that any such error fails the test right away.
tail_size=$((64*1024*1024 + 1536))
truncate -s "$tail_size" tail.fs
/usr/local/sbin/mkntfs -F -q tail.fs 2>/dev/null
/usr/local/sbin/ntfscp -f tail.fs payload.bin /payload.bin
truncate -s "$tail_size" tail.copy    # -b target: same size, like a real device
"$S/partclone.ntfs.exe" -b -s tail.fs -O tail.copy -B -L tail_b.log 2>&1 | tail -1
cmp tail.fs tail.copy
"$S/partclone.ntfs.exe" -c -s tail.fs -O tail.img -B -L tail_c.log 2>&1 | tail -1
"$S/partclone.restore.exe" -s tail.img -O tail.raw -W -C -B -L tail_r.log 2>&1 | tail -1
cmp tail.fs tail.raw
ok "NTFS partial last block: -b copy and -W restore byte-identical"

echo "=== sparse -W -C raw-file restore ==="
"$S/partclone.extfs.exe" -r -s ext4.img -O sparse.raw -W -C -F -B -L sparse.log 2>&1 | tail -1
logical=$(stat -c %s sparse.raw)
alloc512=$(stat -c %b sparse.raw)
echo "logical=$logical allocated=$((alloc512*512))"
[ "$logical" -eq $((128*1024*1024)) ]           # ftruncate extended to device size
[ $((alloc512*512)) -lt $((logical/2)) ]        # holes actually stayed holes
/usr/sbin/e2fsck -fn sparse.raw >/dev/null
ok "sparse raw restore (full logical size, <50% allocated, fsck clean)"

echo
echo "ALL $pass TESTS PASSED"
