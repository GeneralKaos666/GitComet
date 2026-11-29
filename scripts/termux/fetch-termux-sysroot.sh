#!/usr/bin/env bash
# Extracts the Termux packages GitComet links against into a prefix directory,
# so a Linux host can cross-compile for aarch64-linux-android against bionic.
set -euo pipefail

dest="${1:?usage: fetch-termux-sysroot.sh <prefix>}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

main_index="https://packages-cf.termux.dev/apt/termux-main/dists/stable/main/binary-aarch64/Packages.gz"
x11_index="https://packages-cf.termux.dev/apt/termux-x11/dists/x11/main/binary-aarch64/Packages.gz"

curl -fsSL "$main_index" -o "$work/main.gz"
curl -fsSL "$x11_index" -o "$work/x11.gz"
zcat "$work/main.gz" "$work/x11.gz" > "$work/Packages"

packages=(
  alsa-lib
  fontconfig
  freetype
  libwayland
  libwayland-protocols
  libx11
  libxcb
  libxkbcommon
  openssl
  vulkan-headers
  vulkan-loader-generic
  zlib
)

mkdir -p "$dest"
for package in "${packages[@]}"; do
  filename="$(
    awk -v pkg="$package" '
      /^Package: / { name = substr($0, 10) }
      /^Filename: / && name == pkg { print substr($0, 11); exit }
    ' "$work/Packages"
  )"
  if [ -z "$filename" ]; then
    echo "error: $package not found in the Termux indexes" >&2
    exit 1
  fi
  deb="$work/$(basename "$filename")"
  curl -fsSL "https://packages-cf.termux.dev/apt/termux-main/$filename" -o "$deb" 2>/dev/null ||
    curl -fsSL "https://packages-cf.termux.dev/apt/termux-x11/$filename" -o "$deb"
  # Termux debs store absolute paths under /data/data/com.termux/files/usr,
  # so unpack to a scratch root and copy the payload into the requested prefix.
  rm -rf "$work/unpack"
  mkdir -p "$work/unpack"
  dpkg-deb -x "$deb" "$work/unpack"
  cp -a "$work/unpack/data/data/com.termux/files/usr/." "$dest/"
done

for library in libX11.so libxcb.so libxkbcommon.so libwayland-client.so; do
  if [ ! -e "$dest/lib/$library" ]; then
    echo "error: $library missing from $dest/lib" >&2
    exit 1
  fi
done

echo "Termux sysroot ready at $dest"
