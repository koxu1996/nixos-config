# RKE2 v1.35.12+rke2r1 (2026-12-17), in the layout of nixpkgs'
# pkgs/applications/networking/cluster/rke2/1_35/versions.nix, generated the
# way its update-script.sh does. nixpkgs has 1.35.11 at most, whose canal
# still ships the hardened-calico image whose bundled nft segfaults on the
# calico-arp table (projectcalico/calico#13987). 1.35.12's canal
# (3.33.112-build20261209) is built from k3s-root v0.15.5, "Fix nftables
# crash". Drop this once nixpkgs' rke2_1_35 is 1.35.12 or newer.
{
  rke2Version = "1.35.12+rke2r1";
  rke2Commit = "bebfe41adaad39b0b0d1ceb3a7a8a7779a959d32";
  rke2TarballHash = "sha256-H3SBHUnIIXKHXqYXXuYJeQDWuSVs5tRWoy/l8LQ9JR8=";
  rke2VendorHash = "sha256-SSozXifHVWzwflpTGrWXEvsZOKcy1SOjqPykB9qlhOk=";
  k8sImageTag = "v1.35.12-rke2r1-build20261209";
  etcdVersion = "v3.6.17-k3s1-build20261210";
  pauseVersion = "3.10.2";
  ccmVersion = "v1.35-r3-build20261210";
  dockerizedVersion = "v1.35.12-rke2r1";
  helmJobVersion = "v0.14.2-build20261207";
  imagesVersions = with builtins; fromJSON (readFile ./images-versions.json);
}
