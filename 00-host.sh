#!/bin/bash
# Install build tools on the Debian VM and check versions (book chapter 2).
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root

[ "$(uname -m)" = x86_64 ] || die "install the 64-bit (amd64) Debian image"
command -v apt-get >/dev/null || die "this script expects Debian"

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y build-essential bash bison gawk m4 texinfo python3 perl wget \
    ca-certificates xz-utils patch sed tar gzip grep diffutils findutils file \
    util-linux fdisk e2fsprogs

# The book requires these names to point at bash, gawk and bison.
ln -sfn bash /usr/bin/sh
awk --version 2>&1 | grep -q 'GNU Awk' || ln -sfn gawk /usr/bin/awk
command -v yacc >/dev/null || ln -sfn bison /usr/bin/yacc

fail=0
check() {   # check <command> <minimum version>
    local have
    have=$("$1" --version 2>&1 | grep -Eo '[0-9]+\.[0-9.]+' | sed -n 1p) || have=
    if [ -n "$have" ] && printf '%s\n%s\n' "$2" "$have" | sort -VC; then
        printf 'OK    %-9s %s\n' "$1" "$have"
    else
        printf 'FAIL  %-9s %s (need %s or newer)\n' "$1" "${have:-missing}" "$2"; fail=1
    fi
}
check bash 3.2;      check ld 2.13.1;    check bison 2.7;    check sort 8.1
check diff 2.8.1;    check find 4.2.31;  check gawk 4.0.1;   check gcc 5.4
check g++ 5.4;       check grep 2.5.1;   check gzip 1.3.12;  check m4 1.4.10
check make 4.0;      check patch 2.5.4;  check perl 5.8.8;   check python3 3.4
check sed 4.1.5;     check tar 1.22;     check texi2any 5.0; check xz 5.0.0

echo 'int main(){}' | g++ -x c++ - -o /tmp/lfs-gxx-test && rm /tmp/lfs-gxx-test ||
    die "g++ cannot compile"
[ $fail -eq 0 ] || die "fix the FAIL lines above"
echo "Host is ready."
