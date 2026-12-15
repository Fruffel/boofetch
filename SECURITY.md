# Security

Found something scarier than the themes? Please report it privately through
[GitHub's private vulnerability reporting](https://github.com/Fruffel/boofetch/security/advisories/new)
rather than in a public issue or PR.

Release binaries are built by the maintainer from a tagged commit on `main` with
`scripts/release.sh`. No CI is involved, and GitHub Actions is disabled for this repository.
Every archive is listed in `SHA256SUMS` on the release, releases are immutable once published,
and both installers refuse anything whose checksum doesn't match.
