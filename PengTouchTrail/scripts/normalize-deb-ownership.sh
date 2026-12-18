#!/bin/bash
set -euo pipefail
if [[ $# -ne 1 ]]; then echo "usage: $0 package.deb" >&2; exit 2; fi
deb=$1
[[ -f "$deb" ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/root"
dpkg-deb --extract "$deb" "$work/root"
dpkg-deb --control "$deb" "$work/root/DEBIAN"
dpkg-deb --build --root-owner-group -Zxz "$work/root" "$work/normalized.deb"
mv -f "$work/normalized.deb" "$deb"
dpkg-deb --info "$deb" >/dev/null
