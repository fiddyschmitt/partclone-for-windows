#!/bin/bash
# ci/build.sh — build partclone for Windows under Cygwin and package a zip.
#
# Runs both locally (any Cygwin with the packages from ci/README-packages.txt)
# and on GitHub Actions (see .github/workflows). Produces:
#   out/partclone-<version>-win-x64/   staged distribution folder
#   out/partclone-<version>-win-x64.zip
#
# Third-party libraries (libntfs-3g, liburcu) are downloaded, patched for
# Cygwin and installed into /usr/local. See BUILD-WINDOWS.md for the why
# behind every ntfs-3g fix — especially the WINDOWS macro one, which is
# load-bearing for on-disk struct packing.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPS="$ROOT/_deps"
OUT="$ROOT/out"

# Fallbacks are Fedora's lookaside cache, which keeps the identical upstream
# tarballs addressed by their SHA512 (update those with the version). Needed
# since tuxera.com started answering GitHub-hosted runners with HTTP 403.
NTFS3G_VER=2022.10.3
NTFS3G_URL="https://tuxera.com/opensource/ntfs-3g_ntfsprogs-${NTFS3G_VER}.tgz"
NTFS3G_SHA256=f20e36ee68074b845e3629e6bced4706ad053804cbaf062fbae60738f854170c
NTFS3G_SHA512=891589483954423b19bef6e8a174fb4311ad92b6397a0db80f77c72b746bf18c2fa12457a571947f92755637a6bc784188920d4f017ae12a420819ab0d74af59
NTFS3G_MIRROR="https://src.fedoraproject.org/repo/pkgs/ntfs-3g/ntfs-3g_ntfsprogs-${NTFS3G_VER}.tgz/sha512/${NTFS3G_SHA512}/ntfs-3g_ntfsprogs-${NTFS3G_VER}.tgz"

URCU_VER=0.15.6
URCU_URL="https://lttng.org/files/urcu/userspace-rcu-${URCU_VER}.tar.bz2"
URCU_SHA256=850b192096eb11ebf2c70e8f97bc7da7479ee41da1bebeb44e3986908bac414f
URCU_SHA512=53c28821dabfc1e8803c4299f6a9e589c9949d0062dd8aaa4aabb6d77641dfbd2b2c035c50680991d9f228499c12b9b23469044726a6ffce5e84f21f17cabff3
URCU_MIRROR="https://src.fedoraproject.org/repo/pkgs/userspace-rcu/userspace-rcu-${URCU_VER}.tar.bz2/sha512/${URCU_SHA512}/userspace-rcu-${URCU_VER}.tar.bz2"

say() { printf '\n=== %s ===\n' "$*"; }

fetch() { # fetch <dest> <sha256> <url>... (first URL whose file matches wins)
	local dest=$1 sha=$2 url
	shift 2
	if [ ! -f "$dest" ]; then
		say "Downloading $(basename "$dest")"
		for url in "$@"; do
			if { wget -q -O "$dest.part" "$url" || curl -sSLf -o "$dest.part" "$url"; } &&
			   echo "$sha  $dest.part" | sha256sum -c - >/dev/null 2>&1; then
				mv "$dest.part" "$dest"
				break
			fi
			echo "  failed: $url"
		done
		rm -f "$dest.part"
	fi
	echo "$sha  $dest" | sha256sum -c - >/dev/null
}

# Cygwin git refuses repos owned by "other" users on CI runners.
git config --global --add safe.directory '*' 2>/dev/null || true

PCL_VER="$(grep -m1 -oE '[0-9]+\.[0-9]+\.[0-9]+' "$ROOT/configure.ac")"
[ -n "$PCL_VER" ] || { echo "cannot determine partclone version from configure.ac"; exit 1; }
say "Building partclone $PCL_VER for Windows x64"

mkdir -p "$DEPS" "$OUT"

# ---------------------------------------------------------------- ntfs-3g --
say "libntfs-3g + ntfsprogs $NTFS3G_VER"
fetch "$DEPS/ntfs-3g_ntfsprogs-${NTFS3G_VER}.tgz" "$NTFS3G_SHA256" "$NTFS3G_URL" "$NTFS3G_MIRROR"
rm -rf "$DEPS/ntfs-3g_ntfsprogs-${NTFS3G_VER}"
tar -x -z -C "$DEPS" -f "$DEPS/ntfs-3g_ntfsprogs-${NTFS3G_VER}.tgz"
pushd "$DEPS/ntfs-3g_ntfsprogs-${NTFS3G_VER}" >/dev/null

# Use POSIX unix_io (Cygwin exposes /dev/sdXN) instead of win32_io: partclone
# passes POSIX device paths, exactly like on Linux.
sed -i 's%|| defined(__APPLE__) || defined(__DARWIN__)$%|| defined(__APPLE__) || defined(__DARWIN__) || defined(__CYGWIN__)%' \
	include/ntfs-3g/device_io.h

./configure --disable-ntfs-3g --disable-mount-helper --disable-plugins >/dev/null

# CRITICAL: configure defines WINDOWS for Cygwin, and compat.h then does
# `#define __attribute__(X) /*nothing*/`, silently unpacking every on-disk
# struct inside the library only (ABI mismatch vs ntfsprogs and partclone;
# mkntfs segfaults, NTFS volumes get misparsed). Cygwin is POSIX — force the
# non-Windows path. HAVE_WINDOWS_H likewise triggers MSVC-era printf shims.
sed -i -e 's%^#define WINDOWS 1$%/* #undef WINDOWS */%' \
       -e 's%^#define HAVE_WINDOWS_H 1$%/* #undef HAVE_WINDOWS_H */%' config.h
grep -q '#define WINDOWS' config.h && { echo "WINDOWS still defined in config.h"; exit 1; }

# The WINDOWS automake conditional still selects win32_io.c; swap to unix_io.
sed -i -e 's/^am__append_1 = win32_io.c/am__append_1 = unix_io.c/' \
       -e 's/^am__objects_1 = libntfs_3g_la-win32_io.lo/am__objects_1 = libntfs_3g_la-unix_io.lo/' \
	libntfs-3g/Makefile

make -j"$(nproc)" -C libntfs-3g >/dev/null
# rootlibdir defaults to /lib; its install hook then tries to move .so files
# around, which don't exist on Cygwin (DLLs). Same dir = hook no-ops.
make -C libntfs-3g install rootlibdir=/usr/local/lib >/dev/null
make -C include install >/dev/null
mkdir -p /usr/local/lib/pkgconfig
cp libntfs-3g/libntfs-3g.pc /usr/local/lib/pkgconfig/
make -j"$(nproc)" -C ntfsprogs >/dev/null
make -C ntfsprogs install >/dev/null
popd >/dev/null

# ------------------------------------------------------------------- urcu --
say "userspace-rcu $URCU_VER (for XFS)"
fetch "$DEPS/userspace-rcu-${URCU_VER}.tar.bz2" "$URCU_SHA256" "$URCU_URL" "$URCU_MIRROR"
rm -rf "$DEPS/userspace-rcu-${URCU_VER}"
tar -x -j -C "$DEPS" -f "$DEPS/userspace-rcu-${URCU_VER}.tar.bz2"
pushd "$DEPS/userspace-rcu-${URCU_VER}" >/dev/null
./configure --disable-static >/dev/null
make -j"$(nproc)" >/dev/null 2>&1
make install >/dev/null
popd >/dev/null

# -------------------------------------------------------------- partclone --
say "partclone $PCL_VER"
cd "$ROOT"
autoreconf -fi 2>/dev/null
PKG_CONFIG_PATH=/usr/local/lib/pkgconfig ./configure \
	--enable-extfs --enable-ntfs --enable-fat --enable-exfat --enable-hfsp \
	--enable-apfs --enable-f2fs --enable-minix --enable-btrfs --enable-xfs \
	--enable-ncursesw \
	CPPFLAGS=-I/usr/local/include LDFLAGS=-L/usr/local/lib > "$OUT/configure.out"
grep -A20 "Support File System" "$OUT/configure.out" || true
make -j"$(nproc)" >/dev/null

# ---------------------------------------------------------------- package --
say "Packaging"
DIST="$OUT/partclone-${PCL_VER}-win-x64"
rm -rf "$DIST" "$OUT/partclone-${PCL_VER}-win-x64.zip"
mkdir -p "$DIST"

cp "$ROOT"/src/.libs/partclone.*.exe "$DIST/"
# bonus ntfsprogs utilities
cp /usr/local/sbin/mkntfs.exe "$DIST/"
for t in ntfsfix ntfsinfo; do
	cp "/usr/local/bin/$t.exe" "$DIST/" 2>/dev/null || cp "/usr/local/sbin/$t.exe" "$DIST/"
done

# DLL closure: every non-system DLL any exe needs (all Cygwin DLLs are cyg*.dll)
say "Resolving DLL dependencies"
( cd "$DIST" && for f in *.exe; do cygcheck "./$f"; done ) \
	| tr -d '\r' | sed 's/^ *//' | sort -u \
	| grep -iE '\\cyg[^\\]*\.dll$' \
	| while read -r w; do
		u="$(cygpath -u "$w")"
		case "$u" in "$DIST"/*) continue;; esac
		cp -n "$u" "$DIST/"
	done
ls "$DIST"/cygwin1.dll >/dev/null  # sanity: core runtime must be present

cp "$ROOT/ci/dist-extras/README.md" "$DIST/README.md"
cp "$ROOT/ci/dist-extras/test-vhd.ps1" "$DIST/test-vhd.ps1"
cp "$ROOT/COPYING" "$DIST/COPYING"

GIT_SHA="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
cat > "$DIST/SOURCES.txt" <<EOF
partclone $PCL_VER for Windows x64 — corresponding source (GPL-2.0)

partclone $PCL_VER + Windows patches:
    https://github.com/fiddyschmitt/partclone-for-windows (commit $GIT_SHA)
upstream partclone:
    https://github.com/Thomas-Tsai/partclone/releases/tag/$PCL_VER
ntfs-3g/ntfsprogs $NTFS3G_VER (LGPL/GPL):
    $NTFS3G_URL
userspace-rcu $URCU_VER (LGPL-2.1):
    $URCU_URL
Cygwin runtime and libraries (LGPL-3.0 and others):
    https://cygwin.com/ (cygwin, e2fsprogs, openssl, zlib, zstd, xxhash,
    ncurses, libuuid, util-linux, libiconv, gettext — source packages
    available from any Cygwin mirror)
EOF

say "Creating zip"
cd "$OUT"
if command -v zip >/dev/null; then
	zip -qr "partclone-${PCL_VER}-win-x64.zip" "partclone-${PCL_VER}-win-x64"
else
	powershell.exe -NoProfile -Command \
		"Compress-Archive -Path '$(cygpath -w "$DIST")' -DestinationPath '$(cygpath -w "$OUT")\\partclone-${PCL_VER}-win-x64.zip' -Force"
fi
sha256sum "partclone-${PCL_VER}-win-x64.zip"
say "Done: out/partclone-${PCL_VER}-win-x64.zip"
