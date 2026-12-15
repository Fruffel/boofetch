# Security

Found something scarier than the themes? Please report it privately through
[GitHub's private vulnerability reporting](https://github.com/Fruffel/boofetch/security/advisories/new)
rather than in a public issue or PR.

Release binaries are built only by the `release` workflow from a tagged commit, and every
archive is listed in `SHA256SUMS` on the release. `install.sh` refuses to install anything
whose checksum doesn't match.
