#!/bin/bash
# Download and verify every source package (book chapter 3). Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

mkdir -p "$LFS/sources"; chmod a+wt "$LFS/sources"
cd "$LFS/sources"
wget -O wget-list-sysv "$BOOK/wget-list-sysv"
wget -O md5sums "$BOOK/md5sums"

# ftp.gnu.org is often slow or unreachable, so GNU files come from a mirror.
sed -i "s|https://ftp.gnu.org/gnu|$GNU_MIRROR|" wget-list-sysv

# Keep going if one server is down; the checksum step reports what is missing.
wget --input-file=wget-list-sysv --continue --timeout=30 --tries=3 ||
    echo "Some downloads failed."

# Old files disappear from some servers; get anything still missing from an LFS mirror.
for f in $(md5sum -c md5sums 2>/dev/null | sed -n 's/: FAILED.*//p'); do
    echo "Fetching $f from the LFS mirror"
    wget --timeout=30 --tries=3 -O "$f" "$LFS_MIRROR/$f" || rm -f "$f"
done

md5sum -c md5sums ||
    die "missing or damaged files above. Re-run this script, or fetch them from an LFS mirror into $LFS/sources"
chown root:root "$LFS"/sources/*
echo "All sources verified."
