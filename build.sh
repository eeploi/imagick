#!/bin/bash
# Build the ImageMagick packages from upstream's signed tarball.
# Runs as root in a clean ubuntu:26.04 container.
# Usage: build.sh <upstream-version> [out-dir]   e.g. build.sh 7.1.2-39
# On amd64 it also builds the arch: all packages.
set -euo pipefail
shopt -s nullglob

version=${1:?usage: build.sh <upstream-version> [out-dir]}
if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+-[0-9]+$ ]]; then
  echo "build.sh: not an upstream version: $version" >&2
  exit 1
fi

repo=$(cd "$(dirname "$0")" && pwd)
out=$(mkdir -p "${2:-$repo/out}" && cd "${2:-$repo/out}" && pwd)
fingerprint=D8272EF51DA223E4D05B466989AB63D48277377A
upstream=${version/-/.}       # 7.1.2-39 -> 7.1.2.39
work=/build                   # fixed path, so two builds give the same bytes
tree=$work/imagemagick-$upstream
tarball=ImageMagick-$version.tar.xz

export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8 TZ=UTC
umask 022

apt-get update
apt-get install -y --no-install-recommends ca-certificates curl gpg gpgv dpkg-dev

rm -rf "$work"
mkdir -p "$work"
cd "$work"

# Upstream moves the current release to releases/ when the next one is out.
fetched=no
for dir in archive/releases archive; do
  if curl -fsSLO "https://download.imagemagick.org/$dir/$tarball" &&
     curl -fsSLO "https://download.imagemagick.org/$dir/$tarball.asc"; then
    fetched=yes
    break
  fi
done
if [ "$fetched" != yes ]; then
  echo "build.sh: $tarball not found upstream" >&2
  exit 1
fi

# The signature must come from the pinned key, or nothing is built.
export GNUPGHOME=$work/gnupg
mkdir -m 700 "$GNUPGHOME"
gpg --batch --dearmor < "$repo/debian/upstream/signing-key.asc" > "$work/upstream.gpg"
if ! gpgv --status-fd 1 --keyring "$work/upstream.gpg" "$tarball.asc" "$tarball" > "$work/gpgv.status" ||
   ! grep -Eq "^\[GNUPG:\] VALIDSIG .* $fingerprint\$" "$work/gpgv.status"; then
  echo "build.sh: $tarball is not signed by $fingerprint" >&2
  exit 1
fi
echo "build.sh: $tarball signed by $fingerprint"
sha256sum "$tarball"

cp "$tarball" "imagemagick_$upstream.orig.tar.xz"
tar --no-same-owner -xJf "$tarball"
mv "ImageMagick-$version" "$tree"

# The changelog date of a new release comes from the tarball, never from now.
epoch=$(find "$tree" -type f -printf '%T@\n' | sort -n | tail -n 1 | cut -d. -f1)

# Remove what Debian removes when it repacks (Files-Excluded).
awk '/^Files-Excluded:/ {f=1; sub(/^Files-Excluded:/, ""); print; next}
     f && /^[ \t]/ {print; next}
     {f=0}' "$repo/debian/copyright" | tr -s ' \t' '\n' | sed '/^$/d' |
  while read -r pattern; do
    # shellcheck disable=SC2086 # the pattern is a glob on purpose
    (cd "$tree" && for path in $pattern; do rm -rf -- "$path"; done)
  done

cp -R "$repo/debian" "$tree/debian"

# A new upstream release gets its own changelog entry, so it needs no code change.
top=$(dpkg-parsechangelog -l "$tree/debian/changelog" -S Version)
top_upstream=${top#*:}
top_upstream=${top_upstream%-*}
if [ "$top_upstream" != "$upstream" ]; then
  maintainer=$(dpkg-parsechangelog -l "$tree/debian/changelog" -S Maintainer)
  {
    printf 'imagemagick (8:%s-0eeloo1) resolute; urgency=medium\n\n' "$upstream"
    printf '  * New upstream release %s.\n\n' "$version"
    printf ' -- %s  %s\n\n' "$maintainer" "$(date -u -R -d "@$epoch")"
    cat "$repo/debian/changelog"
  } > "$tree/debian/changelog"
fi
echo "build.sh: building $(dpkg-parsechangelog -l "$tree/debian/changelog" -S Version)"

if [ "$(dpkg --print-architecture)" = amd64 ]; then
  scope=(-b)
  apt-get build-dep -y "$tree"
else
  scope=(-B)
  apt-get build-dep -y --arch-only "$tree"
fi

cd "$tree"
dpkg-buildpackage -us -uc "${scope[@]}"

cd "$work"
packages=(*.deb *.ddeb)
cp -- "${packages[@]}" ./*.buildinfo ./*.changes "$out/"
(cd "$out" && sha256sum -- "${packages[@]}" > SHA256SUMS)
cat "$out/SHA256SUMS"
