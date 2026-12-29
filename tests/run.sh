#!/bin/bash
# Test the packages as root in a clean ubuntu:26.04 container.
# Usage: tests/run.sh <upstream-version> <package-dir>...
set -euo pipefail
shopt -s nullglob

version=${1:?usage: tests/run.sh <upstream-version> <package-dir>...}
shift
here=$(cd "$(dirname "$0")" && pwd)
arch=$(dpkg --print-architecture)
sury_fingerprint=15058500A0235D97F5D10063B188E2B695BD4743
export DEBIAN_FRONTEND=noninteractive

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "ok: $*"; }
is_type() { [ "$(file -b --mime-type "$1")" = "$2" ] || fail "$1 is not $2"; }

# Ubuntu's main only: our packages must not need universe.
sed -i 's/^Components: .*/Components: main/' /etc/apt/sources.list.d/ubuntu.sources
apt-get update

debs=()
for dir in "$@"; do
  for deb in "$dir"/*_all.deb "$dir"/*_"$arch".deb; do
    debs+=("$(realpath "$deb")")
  done
done
[ ${#debs[@]} -gt 0 ] || fail "no packages in $*"
apt-get install -y --no-install-recommends file "${debs[@]}"
pass "installed ${#debs[@]} packages from main only"

ours=$(dpkg-query -W -f '${Version}' libmagickcore-7.q16-10)
[[ $ours == "8:${version/-/.}-"* ]] || fail "libmagickcore-7.q16-10 is $ours"
! command -v gs > /dev/null || fail "Ghostscript is installed"
pass "libmagickcore-7.q16-10 $ours, no Ghostscript"

work=$(mktemp -d)
cp "$here/sample.svg" "$here/render.php" "$work/"
cd "$work"

convert_to() { magick "$1" "$2" || fail "magick $1 $2"; is_type "$2" "$3"; }
convert_to sample.svg a.png image/png
convert_to a.png b.jpg image/jpeg
convert_to b.jpg c.webp image/webp
convert_to c.webp d.png image/png
size=$(magick identify -format '%wx%h' d.png)
[ "$size" = 120x60 ] || fail "d.png is $size, not 120x60"
pass "SVG, PNG, JPEG and WebP converted"

formats=$(magick -list format)
grep -Eq '^ *SVG .*RSVG' <<< "$formats" || fail "SVG is not read by librsvg"
pass "SVG is read by librsvg"

refused() {  # refused <what> <command>...: the policy must stop it
  local what=$1
  shift
  if "$@" 2> refused.err; then
    fail "$what was read"
  fi
  grep -Eqi 'security policy|not ?authorized' refused.err || { cat refused.err; fail "$what refused, but not by the policy"; }
  pass "$what refused: $(head -n 1 refused.err)"
}

printf '%s\n' 'viewbox 0 0 10 10' 'fill red' 'rectangle 0,0 9,9' > x.mvg
# MVG is never picked by its extension; ask for it by name.
refused "an MVG file" magick MVG:x.mvg mvg.png
refused "the internal SVG renderer" magick MSVG:sample.svg msvg.png

printf '%s\n' '%PDF-1.4' '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj' \
  '2 0 obj << /Type /Pages /Kids [] /Count 0 >> endobj' 'trailer << /Root 1 0 R >>' '%%EOF' > x.pdf
refused "a PDF" convert x.pdf x.png

# sury.org's PHP and imagick, on our library. PHP itself may need universe.
sed -i 's/^Components: main$/Components: main universe/' /etc/apt/sources.list.d/ubuntu.sources
apt-get update
apt-get install -y --no-install-recommends ca-certificates curl gpg
curl -fsSL -o /usr/share/keyrings/sury-php.gpg https://packages.sury.org/php/apt.gpg
key=$(gpg --show-keys --with-colons /usr/share/keyrings/sury-php.gpg | awk -F: '/^fpr/ {print $10; exit}')
[ "$key" = "$sury_fingerprint" ] || fail "sury.org key is $key"
cat > /etc/apt/sources.list.d/sury-php.sources <<'EOF'
Types: deb
URIs: https://packages.sury.org/php/
Suites: resolute
Components: main
Signed-By: /usr/share/keyrings/sury-php.gpg
EOF
apt-get update

for php in 8.3 8.4 8.5; do
  apt-get install -y --no-install-recommends "php$php-cli" "php$php-imagick"
  now=$(dpkg-query -W -f '${Version}' libmagickcore-7.q16-10)
  [ "$now" = "$ours" ] || fail "php$php-imagick moved libmagickcore-7.q16-10 to $now"
  line=$("php$php" render.php sample.svg "php$php.png")
  [[ $line == "ImageMagick $version Q16 "* ]] || fail "php$php: $line"
  [[ $line == *" 120x60" ]] || fail "php$php rendered: $line"
  is_type "php$php.png" image/png
  pass "php$php-imagick renders SVG to PNG: $line"
done
