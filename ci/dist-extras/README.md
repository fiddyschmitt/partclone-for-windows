# partclone for Windows (Cygwin build)

Native Windows builds of [partclone](https://partclone.org), compiled with the
Cygwin GCC toolchain from https://github.com/fiddyschmitt/partclone-for-windows
(branch `windows` = upstream release + Windows patches). Everything needed is
in this folder — the `cyg*.dll` files are the runtime and must stay next to
the `.exe`s (no Cygwin installation is required to use them).

## Included tools

| Tool | Purpose |
|---|---|
| `partclone.ntfs.exe` | Clone/restore NTFS (via libntfs-3g) |
| `partclone.extfs.exe` | Clone/restore ext2/ext3/ext4 |
| `partclone.fat.exe` / `partclone.exfat.exe` | FAT12/16/32 and exFAT |
| `partclone.btrfs.exe` / `partclone.xfs.exe` | btrfs and XFS |
| `partclone.hfsp.exe`, `partclone.apfs.exe`, `partclone.f2fs.exe`, `partclone.minix.exe` | HFS+, APFS, F2FS, minix |
| `partclone.dd.exe` | Sector-by-sector clone of any partition (filesystem-agnostic) |
| `partclone.imager.exe` | Filesystem-aware imaging front-end |
| `partclone.restore.exe` | Restore any partclone image |
| `partclone.chkimg.exe` | Verify an image file |
| `partclone.info.exe` | Show image metadata |
| `partclone.ntfsfixboot.exe` | Fix NTFS boot sector geometry |
| `mkntfs.exe`, `ntfsfix.exe`, `ntfsinfo.exe` | Bonus ntfsprogs utilities |

## Naming disks: use Linux-style device paths

The tools accept **Cygwin POSIX device names**, exactly like on Linux:

- `/dev/sda` = physical disk 0, `/dev/sdb` = disk 1, …
- `/dev/sda1` = first partition of disk 0, etc.

Map Windows disks with `Get-Disk` / `Get-Partition` in PowerShell; disk *N*
in Windows is `/dev/sd{a+N}` (Disk 0 → sda, Disk 1 → sdb, …) and partition
*M* is appended as a number (`/dev/sdb2` = Disk 1, partition 2).

## Examples (run in an elevated PowerShell or cmd, from this folder)

```powershell
# Back up an NTFS partition (Disk 1, partition 2) to an image
.\partclone.ntfs.exe -c -s /dev/sdb2 -o D:\backups\data.pcl.img

# Restore it
.\partclone.ntfs.exe -r -s D:\backups\data.pcl.img -o /dev/sdb2

# Verify / inspect an image
.\partclone.chkimg.exe -s D:\backups\data.pcl.img
.\partclone.info.exe -s D:\backups\data.pcl.img

# Restore an image into a sparse raw file (only used blocks allocate)
.\partclone.ntfs.exe -r -s D:\backups\data.pcl.img -O D:\raw\disk.raw -W -C -F

# Raw sector clone of any partition
.\partclone.dd.exe -s /dev/sdb2 -o D:\backups\raw.img
```

Add `-N` for the ncurses text UI (works best inside a Cygwin/mintty terminal).
Without `-N` you get the classic stderr progress output.

`test-vhd.ps1` (elevated PowerShell) creates a throwaway VHDX and exercises a
full clone → verify → restore cycle against a real `/dev/sdXN` device path
without touching any physical disk.

## Important caveats

- **Administrator required** for any `/dev/...` access. File-to-file
  operations need no elevation.
- **Never image a mounted, in-use volume** (especially the running `C:`).
  There is no VSS/snapshot integration, and the Linux "is it mounted?" check
  does not see Windows mounts, so you may get **no warning** — the resulting
  image of a hot volume will be inconsistent. Take the volume offline first
  (`diskpart` → `select volume N` → `offline volume`), or image disks that
  Windows hasn't mounted. NTFS partitions left "dirty" by Windows Fast
  Startup/hibernation will be refused (run `ntfsfix.exe -d` or boot Windows
  fully and shut down cleanly).
- **ext4**: built against Cygwin's libext2fs (1.44.x); filesystems using very
  new ext4 features may be rejected.
- `partclone.imgfuse` (mounting images) is not available — no FUSE on Windows.
- Direct I/O flags (`--read-direct-io`/`--write-direct-io`) are accepted but
  are no-ops (Cygwin has no O_DIRECT).

## Windows-specific changes vs upstream partclone

- `-C` also skips the free-space check on `-W` raw-file restores.
- `-W` restore targets on NTFS get the sparse attribute re-applied, so only
  written blocks allocate real disk space.
- Default logfile falls back to `%TEMP%\partclone.log` when `/var/log` does
  not exist.

## Licenses / source

GPL-2.0. See `COPYING` and `SOURCES.txt` for the exact corresponding source
of every component in this folder.
