# mammon in observe mode (its Phase 0): reads BTC/XMR quotes from eigenwallet makers, compares
# them with exchange reference prices and logs everything to /var/lib/mammon. It sends no
# transaction, holds no keys and takes no deposits; this build refuses every mode other than
# observe. Source and docs: the mammon repository (docs/OPERATING.md).
#
# Network: every maker connection goes through the bot's own Tor client (mammon-tor, SOCKS on
# 127.0.0.1:9060, separate from the onion service's tor, limited to one core); reference
# prices come over HTTPS. Nothing here talks to a Monero node. Tor relays listen on any port,
# though, and one guard relay in the consensus of 2026-12-09 used a port egress-guard.nix
# drops, so the client is told never to use those ports: the guard's counters then only move
# for real Monero traffic. Keep the list equal to monero_ports there.
#
# Dashboard: loopback only. `ssh -L 8787:127.0.0.1:8787 nixvps`, then http://127.0.0.1:8787.
# The sign-in token is /var/lib/mammon/dashboard.token (written on first start, mode 0600).
#
# Haveno (RetoSwap), the second venue, is off. Its daemon keeps a Monero wallet in sync and
# needs a fast node; node.silkmoney.net is the only route this host may use, and on 2026-12-09
# it delivered 24 kB/s per connection, too slow for that wallet. Once it is fast: import
# mammon.nixosModules.haveno-daemon, enable services.haveno-daemon with
# xmrNode = "https://node.silkmoney.net" and useTorForXmr = "off", and set
# services.mammon.settings.venues.haveno (nix/example.nix in the mammon repository).
#
# Updating: docs/OPERATING.md there, "Deploying on a NixOS host". nixvps cannot fetch the
# mammon input from itself; extraDependencies keeps the pinned source in the system closure,
# so the nightly update finds it in the store.
{ mammon, ... }:
{
  imports = [ mammon.nixosModules.mammon ];

  services.mammon = {
    enable = true;
    mode = "observe";
    dashboardBind = "127.0.0.1:8787";
    tor.enable = true;
    tor.extraConfig = ''
      ReachableAddresses reject *:3333, reject *:18080, reject *:18081, reject *:18083, reject *:18089, reject *:37888, reject *:37889, accept *:*
    '';
    # What the funnel pretends to hold while no wallet is attached.
    settings.observe.assumed_inventory = [
      { venue = "eigenwallet"; btc = "0.01"; }
    ];
  };

  system.extraDependencies = [ mammon.outPath ];
}
