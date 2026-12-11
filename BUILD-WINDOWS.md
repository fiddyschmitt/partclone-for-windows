# Building partclone for Windows (Cygwin)

`ci/build.sh` is the single source of truth — it performs every step below
and is what CI runs. This document explains the *why*, especially the
non-obvious third-party fixes.

## Toolchain

MSVC cannot compile partclone (POSIX-only codebase). Everything is built with
Cygwin GCC. Unattended Cygwin install with the required packages:

```
setup-x86_64.exe -q --no-admin -R C:\cygwin64 -s https://mirrors.kernel.org/sourceware/cygwin/ \
  -P gcc-core,gcc-g++,make,automake,autoconf,libtool,pkg-config,git,patch,wget,zip,bison,flex,gettext-devel,libuuid-devel,libssl-devel,zlib-devel,libzstd-devel,libxxhash-devel,libncurses-devel,libext2fs-devel,libcom_err-devel,libblkid-devel,e2fsprogs
```

(CI uses `cygwin/cygwin-install-action` with the same package list — see
`.github/workflows/build.yml`.)

Note: Cygwin does **not** package `dosfstools`, `mtools`, `liburcu`, or
`libntfs-3g` — the latter two are built from source by `ci/build.sh`.

## Third-party libraries (into /usr/local)

### ntfs-3g + ntfsprogs 2022.10.3 — three required fixes

Configured with `--disable-ntfs-3g --disable-mount-helper --disable-plugins`
(no FUSE on Windows), then:

1. **`config.h`: undefine `WINDOWS`.** This is critical and subtle.
   `include/ntfs-3g/compat.h` contains an MSVC-compat block:
   `#ifdef WINDOWS ... #define __attribute__(X) /*nothing*/`. configure
   defines `WINDOWS` for Cygwin, which silently deletes every
   `__attribute__((packed))` — but only in the **library** translation units
   (they include compat.h; ntfsprogs and partclone don't). Result: on-disk
   NTFS structures compile unpacked inside libntfs-3g (`MFT_RECORD` becomes
   56 bytes instead of 48) while every consumer uses packed ones. mkntfs
   segfaults and real NTFS volumes would be misparsed. Cygwin is POSIX; it
   must not take the MSVC path.
2. **`config.h`: undefine `HAVE_WINDOWS_H`.** Same idea at tool level:
   ntfsprogs' `utils.h` wraps printf with format-rewriting macros for native
   Windows; unnecessary and uncompilable on Cygwin.
3. **Use `unix_io.c` instead of `win32_io.c`** so devices are opened via
   POSIX paths (`/dev/sda1`), consistent with the rest of partclone:
   a `__CYGWIN__` guard in `include/ntfs-3g/device_io.h` plus a source-list
   swap in the generated `libntfs-3g/Makefile`.

Fixes 1–2 are post-`configure` edits (config.h is generated), so they live as
`sed` steps in `ci/build.sh`, with a guard that fails the build if the
pattern ever stops matching.

### userspace-rcu 0.15.x (needed by the bundled XFS 6.13 code)

Builds clean under Cygwin: `./configure --disable-static && make install`.

## partclone itself

All Cygwin portability changes are proper commits on the `windows` branch —
`git log <upstream-tag>..windows -- src` shows them. Summary: guarded `linux/*.h`
includes (cygwin/fs.h, cygwin/hdreg.h), `O_DIRECT`/`O_LARGEFILE`/`lseek64`/
`off64_t` fallbacks, XFS platform shims (memfd emulation via unlinked temp
file, `hasmntopt`, `EUCLEAN`, `fls` rename), f2fs Linux-only feature defines
removed from `src/Makefile.am`, exfat endian branch, `src/btrfs/cygwin-compat/`
stub headers for `linux/*.h` + `asm/byteorder.h`, ELF-only crc32c assembly
dropped, a non-weak `post_clone_fixup` default (PE weak symbols don't resolve
across objects), TEMP logfile fallback, and the two Windows feature tweaks
(`-C`/`-W` free-space skip, NTFS sparse flag on `-W` targets).

Build:

```
autoreconf -fi
PKG_CONFIG_PATH=/usr/local/lib/pkgconfig ./configure \
  --enable-extfs --enable-ntfs --enable-fat --enable-exfat --enable-hfsp \
  --enable-apfs --enable-f2fs --enable-minix --enable-btrfs --enable-xfs \
  --enable-ncursesw CPPFLAGS=-I/usr/local/include LDFLAGS=-L/usr/local/lib
make -j$(nproc)
```

## Packaging

Real binaries are in `src/.libs/` (files in `src/` are libtool wrappers).
`ci/build.sh` stages `out/partclone-<ver>-win-x64/` with all exes, the bonus
ntfsprogs tools, and the complete DLL closure computed at build time via
`cygcheck` (all Cygwin DLLs match `cyg*.dll`; system DLLs are excluded), plus
README, `test-vhd.ps1`, `COPYING` and a generated `SOURCES.txt` (GPL
corresponding-source pointers), then zips it.

## Testing

- `ci/test.sh` (Cygwin, uses `src/.libs` binaries): ext4 and NTFS
  clone/restore round-trips with random-payload verification (`debugfs` /
  `ntfscp`+`ntfscat`), `e2fsck`, `chkimg`, a `-b` copy and `-W -C` restore
  of an NTFS volume whose last block is partial (both must match the source
  byte for byte; 0.3.53's `-b` failed there), and a sparse `-W -C` restore
  check (full logical size, <50 % allocated).
- `ci/test-dist.ps1` (plain PowerShell, uses the staged dist): runs every
  packaged exe and a functional clone+chkimg — this is the DLL-completeness
  gate, executed exactly the way end users run the tools.
- `ci/dist-extras/test-vhd.ps1` ships in the zip for an elevated real-device
  smoke test against a throwaway VHDX.

**Gotcha:** never spawn the packaged dist exes from *inside* a Cygwin shell —
they carry their own `cygwin1.dll`, and two different cygwin1.dll images in
one process tree fail silently. PowerShell/cmd only (or use `src/.libs`
binaries within Cygwin). Related: Git Bash (MSYS) mangles `/dev/...`
arguments passed to Cygwin programs — use PowerShell/cmd for device work.

## Updating to a new upstream release

```
ci/update-to.sh <version>      # fetch upstream, rebase 'windows' onto the tag
ci/build.sh && ci/test.sh      # local sanity (optional; CI re-does it)
git push --force-with-lease origin windows
gh workflow run build-release.yml -f version=<version> -f publish=true
```

If `update-to.sh` warns that upstream added workflows, `git rm` them in the
"ci: drop inherited upstream workflows" commit: only `build`,
`build-release` and `check-upstream` belong in this repo.

The daily `check-upstream` workflow opens an issue with this checklist
whenever upstream publishes a release we haven't packaged.
