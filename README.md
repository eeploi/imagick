# ImageMagick for Ubuntu 26.04

ImageMagick packages for Ubuntu 26.04, built from upstream's signed source.

On Ubuntu 26.04, ImageMagick is in universe. In 2026 its security fixes for 26.04 went to Ubuntu Pro only. These packages keep Ubuntu's package names with a newer version, so apt takes them as an update.

- Source: upstream's signed tarball, checked against a pinned key.
- Packaging: Ubuntu's own, with small changes listed in `debian/changelog`.
- Hardened: no Ghostscript, no liquid rescale, `policy-websafe.xml` as the policy.
- Builds and tests: GitHub Actions, amd64 and arm64.

Not ready yet. A signed apt source at `mirror.eeloo.org` comes later.

## Build

`./build.sh 7.1.2-39` builds the packages for one upstream release.
It runs as root in a clean `ubuntu:26.04` container.
CI builds the release in `upstream-version`, twice per CPU, and checks both builds match.
`tests/run.sh` installs the packages and tests them.

## License

The files in this repo are MIT, see [LICENSE.md](LICENSE.md). ImageMagick has its own licence.
