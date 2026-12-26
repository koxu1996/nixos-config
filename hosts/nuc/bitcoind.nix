# Bitcoin Core full node (mainnet, unpruned, no txindex) for SilkMoney's own on-chain stats:
# a scanner on this box walks every block over RPC (getblock verbosity 3 needs the undo data,
# so no pruning). Private, like the Monero node:
#   - no inbound P2P from outside: it listens on 127.0.0.1:8333 only, for BasicSwap's pruned
#     node on this box (basicswap.nix) to fetch blocks from; nothing opened in the firewall;
#   - RPC on 127.0.0.1 only, cookie auth (no password in this public repo). The cookie is
#     group-readable (rpccookieperms=group), so a local reader joins the bitcoind-main group;
#   - blocksonly: no mempool relay, which keeps the home line quiet after the initial sync.
# dbcache is large for the initial block download (box: 30 GB RAM, Monero and ZFS ARC take
# about 10); it can come down to ~2000 once the node is synced.
#
#   sudo -u bitcoind-main bitcoin-cli -datadir=/var/lib/bitcoind getblockchaininfo
{ pkgs, ... }:
{
  services.bitcoind.main = {
    enable = true;
    dataDir = "/var/lib/bitcoind";
    prune = 0; # Unpruned: historical blocks and their undo data stay.
    dbCache = 4000; # MiB. Synced (2026-12-26); was 12000 for the initial download.
    extraConfig = ''
      server=1
      listen=1
      bind=127.0.0.1:8333
      whitelist=download@127.0.0.1
      txindex=0
      blocksonly=1
      disablewallet=1
      rpcbind=127.0.0.1
      rpcallowip=127.0.0.1
      rpccookieperms=group
      rpcthreads=8
      rpcworkqueue=64
    '';
  };

  systemd.services.bitcoind-main = {
    # Flushing a 12 GB dbcache takes minutes; a SIGKILL mid-flush means a long replay.
    serviceConfig.TimeoutStopSec = "20min";
    unitConfig.RequiresMountsFor = [ "/var/lib/bitcoind" ];
  };

  # The chain (~750 GB, Dec 2026) has its own dataset, like Monero's (monero.nix):
  # rpool/safe/bitcoin, mountpoint=legacy, recordsize=1M (block files are large and written
  # sequentially). Created by hand on 2026-12-21 with
  #   zfs create -o mountpoint=legacy -o recordsize=1M rpool/safe/bitcoin
  # and declared in disko.nix for a reinstall. Under rpool/safe, so it survives the root
  # rollback.
  fileSystems."/var/lib/bitcoind" = {
    device = "rpool/safe/bitcoin";
    fsType = "zfs";
  };
}
