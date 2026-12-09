#!/usr/bin/env nix-shell
#!nix-shell -i bash -p curl gnupg python3
# Bump pkgs/claude-desktop/default.nix to the newest release in Anthropic's apt repository.
# Trust chain: the repo's Release file must carry a good signature from the key with the
# fingerprint Anthropic's docs publish; each architecture's Packages index must match the
# checksum in that signed file; the .deb hashes written into default.nix come from those
# indexes (fetchurl then checks the download against them).
set -euo pipefail
FPR=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE
BASE=https://downloads.claude.ai/claude-desktop/apt/stable
NIX=$(dirname "$(readlink -f "$0")")/default.nix
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GNUPGHOME=$tmp/gnupg; mkdir -m700 "$GNUPGHOME"

curl -fsSL -o "$tmp/key.asc" https://downloads.claude.ai/claude-desktop/key.asc
gpg -q --import "$tmp/key.asc" 2>/dev/null
[ "$(gpg --with-colons --fingerprint | awk -F: '/^fpr/ {print $10; exit}')" = "$FPR" ] \
  || { echo "signing key fingerprint mismatch" >&2; exit 1; }
curl -fsSL -o "$tmp/Release" "$BASE/dists/stable/Release"
curl -fsSL -o "$tmp/Release.gpg" "$BASE/dists/stable/Release.gpg"
gpg --status-fd 1 --verify "$tmp/Release.gpg" "$tmp/Release" 2>/dev/null | grep -q "VALIDSIG $FPR" \
  || { echo "Release signature not valid" >&2; exit 1; }

for arch in arm64 amd64; do
  curl -fsSL -o "$tmp/Packages-$arch" "$BASE/dists/stable/main/binary-$arch/Packages"
done

python3 -I - "$tmp" "$NIX" <<'EOF'
import hashlib, re, sys
tmp, nix = sys.argv[1], sys.argv[2]
release = open(f"{tmp}/Release").read()
sha256_section = release.split("\nSHA256:\n", 1)[1].split("\n\n")[0]
src = open(nix).read()
version = None
for arch in ("arm64", "amd64"):
    data = open(f"{tmp}/Packages-{arch}", "rb").read()
    signed = re.search(rf"^ ([0-9a-f]{{64}}) +\d+ main/binary-{arch}/Packages$", sha256_section, re.M).group(1)
    if hashlib.sha256(data).hexdigest() != signed:
        sys.exit(f"{arch}: Packages index does not match the signed Release")
    recs = [dict(l.split(": ", 1) for l in r.splitlines() if ": " in l and not l.startswith(" "))
            for r in data.decode().split("\n\n") if r.strip()]
    newest = max(recs, key=lambda r: [int(x) for x in r["Version"].split(".")])
    if version and newest["Version"] != version:
        sys.exit(f"architectures disagree on the newest version ({version} vs {newest['Version']})")
    version = newest["Version"]
    src = re.sub(rf'(arch = "{arch}"; sha256 = ")[0-9a-f]{{64}}', rf'\g<1>{newest["SHA256"]}', src)
    print(f"{arch}: {version} {newest['SHA256']}")
src = re.sub(r'(version = ")[^"]+', rf"\g<1>{version}", src, count=1)
open(nix, "w").write(src)
EOF
