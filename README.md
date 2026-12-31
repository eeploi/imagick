# ImageMagick for Ubuntu 26.04

ImageMagick packages for Ubuntu 26.04, built from upstream's signed source.

On Ubuntu 26.04, ImageMagick is in universe. In 2026 its security fixes for 26.04 went to Ubuntu Pro only. These packages keep Ubuntu's package names with a newer version, so apt takes them as an update.

- Source: upstream's signed tarball, checked against a pinned key.
- Packaging: Ubuntu's own, with small changes listed in `debian/changelog`.
- Hardened: no Ghostscript, no liquid rescale, `policy-websafe.xml` as the policy.
- Builds and tests: GitHub Actions, amd64 and arm64. Every upstream release is built.

## Add the source

The key, `keys/eeloo-archive.asc`, has the fingerprint `3BADC582125F618053B69999705BA9E904855288`.

```sh
sudo install -d -m 0755 /etc/apt/keyrings
sudo curl -fsSL -o /etc/apt/keyrings/eeloo-archive.asc \
  https://raw.githubusercontent.com/eeploi/imagick/main/keys/eeloo-archive.asc
gpg --show-keys /etc/apt/keyrings/eeloo-archive.asc
```

`/etc/apt/sources.list.d/eeloo.sources`:

```
Types: deb
URIs: https://mirror.eeloo.org/eeloo/ubuntu
Suites: resolute
Components: main
Signed-By: /etc/apt/keyrings/eeloo-archive.asc
```

`/etc/apt/preferences.d/eeloo` lets apt take only ImageMagick from this source:

```
Package: *
Pin: release o=eeloo
Pin-Priority: -1

Package: imagemagick* libmagick*
Pin: release o=eeloo
Pin-Priority: 500
```

Then `sudo apt-get update`. For PHP, sury.org's `php8.5-imagick` works on these packages:

```sh
sudo apt-get install --no-install-recommends php8.5-imagick libmagickcore-7.q16-10-extra
```

`--no-install-recommends` keeps Ghostscript out. The `-extra` package reads SVG.

## Build

`./build.sh 7.1.2-39` builds the packages for one upstream release.
It runs as root in a clean `ubuntu:26.04` container.
CI builds upstream's newest signed release, twice per CPU, and checks both builds match.
`tests/run.sh` installs the packages and tests them.
`bin/index` writes the unsigned index.

Each day, a workflow looks for a new upstream release. If it isn't published yet, it starts a build on main.

## Release

The key is made once, on the maintainer's machine:

```sh
gpg --quick-generate-key "eeloo archive" ed25519 sign never
```

gpg asks for the key's password. It is never stored, passed or logged.
`gpg --armor --export "eeloo archive" > keys/eeloo-archive.asc` writes the public key.

`bin/release` publishes the newest green build on main:

1. It checks that both builds per CPU match and that the index matches the packages.
2. It asks, then signs `InRelease` and `Release.gpg` with the key and checks them with `gpgv`.
3. It publishes everything as a GitHub release.

`bin/release --check` runs the checks only.
A workflow then checks the release's signature and files, and copies them to the bucket.
Last, it installs from `mirror.eeloo.org` as this README says, on both CPUs.

## License

The files in this repo are MIT, see [LICENSE.md](LICENSE.md). ImageMagick has its own licence.
