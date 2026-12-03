# Never connect out to Monero or P2Pool from this host (netcup abuse notice, 2026-12;
# the server was reactivated on that promise). Drops outgoing traffic to the Monero
# p2p/RPC/wallet-RPC, P2Pool and stratum ports on the public interface, for the host
# (output) and for every pod (forward). In its own nftables table, so neither the NixOS
# firewall nor RKE2/Canal rewrites it. Monero data reaches the cluster over HTTPS
# (node.silkmoney.net), which this does not touch.
{ pkgs, ... }:
let
  rules = pkgs.writeText "egress-guard.nft" ''
    table inet egress_guard {
      set monero_ports {
        type inet_service
        elements = { 3333, 18080, 18081, 18083, 18089, 37888, 37889 }
      }
      chain output {
        type filter hook output priority -10; policy accept;
        oifname "ens3" tcp dport @monero_ports counter drop
        oifname "ens3" udp dport @monero_ports counter drop
      }
      chain forward {
        type filter hook forward priority -10; policy accept;
        oifname "ens3" tcp dport @monero_ports counter drop
        oifname "ens3" udp dport @monero_ports counter drop
      }
    }
  '';
  nft = "${pkgs.nftables}/bin/nft";
in
{
  systemd.services.egress-guard = {
    description = "Drop outgoing Monero/P2Pool traffic";
    wantedBy = [ "multi-user.target" ];
    before = [ "network-pre.target" "rke2-server.service" ];
    wants = [ "network-pre.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    # add+delete makes a reload replace the table instead of failing on it
    script = ''
      ${nft} add table inet egress_guard
      ${nft} delete table inet egress_guard
      ${nft} -f ${rules}
    '';
    reload = ''
      ${nft} add table inet egress_guard
      ${nft} delete table inet egress_guard
      ${nft} -f ${rules}
    '';
    reloadIfChanged = true;
  };
}
