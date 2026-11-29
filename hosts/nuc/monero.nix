# Monero archive node (unpruned) for Silk. Private: the public face is the FlokiNET VPS,
# whose caddy forwards wallets' RPC here over Tailscale, so the home IP is never in DNS.
#   - P2P 18080: open (works outbound-only too; forward the port on the router for inbound).
#   - restricted RPC 18089: bound to all interfaces, but the firewall only lets it in on
#     tailscale0 (trusted), so LAN/WAN cannot reach it.
#   - full RPC 18081: localhost only.
# Ban list: the mining-pool IPs from silk nix/silk-monerod/mining-pools.txt (the list that
# kept netcup happy), plus the Monero Research Lab spy-node list pinned in mrl-ban-list.txt.
{ pkgs, ... }:
{
  services.monero = {
    enable = true;
    dataDir = "/var/lib/monero";
    prune = false;
    rpc.address = "127.0.0.1";
    rpc.port = 18081;
    limits.upload = 2048; # kB/s, about 2 MB/s: keeps the home uplink usable.
    banlist = pkgs.concatText "monero-ban-list" [
      ./monero-ban-list.txt
      ./mrl-ban-list.txt
    ];
    extraConfig = ''
      p2p-bind-port=18080
      rpc-restricted-bind-ip=0.0.0.0
      rpc-restricted-bind-port=18089
      confirm-external-bind=1
      disable-rpc-ban=1
      enable-dns-blocklist=1
      no-igd=1
      no-zmq=1
      check-updates=disabled
      out-peers=24
      in-peers=64
    '';
  };

  networking.firewall.allowedTCPPorts = [ 18080 ];

  # The chain (~250 GB and growing) has its own dataset, not the shared /persist one: LMDB
  # writes 4K pages at random, and 128K records (persist's default) turned each into a
  # 128K rewrite. rpool/safe/monero: recordsize=16K, compression=off (the chain barely
  # compresses), atime=off, mountpoint=legacy. Created by hand on 2026-11-28 with
  #   zfs create -o mountpoint=legacy -o recordsize=16K -o compression=off -o atime=off rpool/safe/monero
  # and declared in disko.nix for a reinstall. It lives under rpool/safe, so it survives the
  # root rollback like /persist does.
  fileSystems."/var/lib/monero" = {
    device = "rpool/safe/monero";
    fsType = "zfs";
  };
  systemd.services.monero.unitConfig.RequiresMountsFor = [ "/var/lib/monero" ];
}
