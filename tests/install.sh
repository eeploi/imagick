#!/bin/bash
# After publishing: add the source as the README says and install sury.org's
# php8.5-imagick on our library. Runs as root in a clean ubuntu:26.04 container.
# Usage: tests/install.sh <version>   e.g. 8:7.1.2.39-0eeloo1
set -euo pipefail

version=${1:?usage: tests/install.sh <version>}
here=$(cd "$(dirname "$0")" && pwd)
sury_fingerprint=15058500A0235D97F5D10063B188E2B695BD4743
export DEBIAN_FRONTEND=noninteractive

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "ok: $*"; }
fingerprint() { gpg --show-keys --with-colons "$1" | awk -F: '/^fpr:/ {print $10; exit}'; }
candidate() { apt-cache policy "$1" | awk '/Candidate:/ {print $2}'; }

apt-get update
apt-get install -y --no-install-recommends ca-certificates curl gpg

# The README's steps.
install -d -m 0755 /etc/apt/keyrings
curl -fsSL -o /etc/apt/keyrings/eeloo-archive.asc \
  https://raw.githubusercontent.com/eeploi/imagick/main/keys/eeloo-archive.asc
key=$(fingerprint /etc/apt/keyrings/eeloo-archive.asc)
[ "$key" = "$(fingerprint "$here/../keys/eeloo-archive.asc")" ] || fail "the key on GitHub is $key"
grep -qF "\`$key\`" "$here/../README.md" || fail "the README does not show $key"
pass "key $key"

cat > /etc/apt/sources.list.d/eeloo.sources <<'EOF'
Types: deb
URIs: https://mirror.eeloo.org/eeloo/ubuntu
Suites: resolute
Components: main
Signed-By: /etc/apt/keyrings/eeloo-archive.asc
EOF
cat > /etc/apt/preferences.d/eeloo <<'EOF'
Package: *
Pin: release o=eeloo
Pin-Priority: -1

Package: imagemagick* libmagick*
Pin: release o=eeloo
Pin-Priority: 500
EOF
apt-get update

got=$(candidate libmagickcore-7.q16-10)
[ "$got" = "$version" ] || fail "apt would install libmagickcore-7.q16-10 $got"
# The source also has the Perl packages; the pin must refuse them.
got=$(candidate libimage-magick-q16-perl)
[ "$got" != "$version" ] || fail "the pin lets libimage-magick-q16-perl through"
pass "apt takes libmagickcore-7.q16-10 $version from the source; the pin refuses the Perl packages"

curl -fsSL -o /usr/share/keyrings/sury-php.gpg https://packages.sury.org/php/apt.gpg
[ "$(fingerprint /usr/share/keyrings/sury-php.gpg)" = "$sury_fingerprint" ] || fail "the sury.org key changed"
cat > /etc/apt/sources.list.d/sury-php.sources <<'EOF'
Types: deb
URIs: https://packages.sury.org/php/
Suites: resolute
Components: main
Signed-By: /usr/share/keyrings/sury-php.gpg
EOF
apt-get update
apt-get install -y --no-install-recommends php8.5-cli php8.5-imagick libmagickcore-7.q16-10-extra

got=$(dpkg-query -W -f '${Version}' libmagickcore-7.q16-10)
[ "$got" = "$version" ] || fail "libmagickcore-7.q16-10 $got is installed"
! command -v gs > /dev/null || fail "Ghostscript is installed"
upstream=${version#*:}
upstream=${upstream%-*}
upstream=${upstream%.*}-${upstream##*.}
work=$(mktemp -d)
cp "$here/sample.svg" "$here/render.php" "$work/"
cd "$work"
line=$(php8.5 render.php sample.svg out.png)
[[ $line == "ImageMagick $upstream Q16 "* ]] || fail "php8.5: $line"
[[ $line == *" 120x60" ]] || fail "php8.5 rendered: $line"
pass "php8.5-imagick renders SVG to PNG on our library: $line"
