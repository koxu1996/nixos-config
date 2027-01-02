# mammon in observe mode (its Phase 0): reads BTC/XMR quotes from eigenwallet makers and from
# the RetoSwap (Haveno) offer book, compares them with exchange reference prices and logs
# everything to /var/lib/mammon. It sends no transaction, holds no funds and takes no
# deposits; this build refuses every mode other than observe. Source and docs: the mammon
# repository (docs/OPERATING.md).
#
# Network: every maker connection goes through the bot's own Tor client (mammon-tor, SOCKS on
# 127.0.0.1:9060, separate from the onion service's tor, limited to one core); reference
# prices come over HTTPS. Tor relays listen on any port, and one guard relay in the consensus
# of 2026-12-09 used a port egress-guard.nix drops, so the Tor clients here are told never to
# use those ports: the guard's counters then only move for real Monero traffic. Keep
# guardedPorts equal to monero_ports there.
#
# Haveno: RetoSwap's offer book is only readable through that network's own daemon
# (haveno-daemon, API on 127.0.0.1:9998, state in /var/lib/haveno). It joins the network over
# its bundled Tor and keeps a Monero wallet in sync, which stays empty: it posts no offer and
# takes none. The wallet talks to one Monero node only, node.silkmoney.net over HTTPS, the
# route this host may use; the headless daemon never moves to other nodes by itself (read in
# its source, v1.14.0). The node has to be fast: at 24 kB/s per connection (2026-12-09, before
# the nuc's MTU fix) the wallet never finished its first sync. Limited to two cores.
# /etc/mammon-secrets/haveno-api-password is the password of the daemon's loopback API,
# generated on the host, readable by root only.
#
# Bisq: Bisq 1's XMR offer book is likewise only readable through a node of its network
# (bisq-daemon, built from source by the mammon flake, API on 127.0.0.1:9988, state in
# /var/lib/bisq). It joins the network over its bundled Tor, keeps an empty Bitcoin wallet in
# sync through Bitcoin nodes over Tor, and holds a copy of the Bisq DAO's state; it posts no
# offer and takes none. It makes no Monero connection at all: Bisq runs neither a Monero
# wallet nor a node, and its source names no Monero port (read at v1.10.13). Its Tor is kept
# off the guarded ports like the others. The daemon starts only with Bisq's User Agreement
# accepted; the owner read it and accepted it on 2026-12-10. Limited to two cores. Bisq's own
# sandbox for its Tor cannot work on NixOS (the bundled Tor needs nix-ld, which fails inside
# it), so the module starts the daemon with that sandbox off and the unit confines Tor.
# /etc/mammon-secrets/bisq-api-password is the password of its loopback API, generated on the
# host, readable by root only.
#
# Dashboard: loopback only. `ssh -L 8787:127.0.0.1:8787 nixvps`, then http://127.0.0.1:8787.
# The sign-in token is /var/lib/mammon/dashboard.token (written on first start, mode 0600).
#
# Updating: docs/OPERATING.md there, "Deploying on a NixOS host". nixvps cannot fetch the
# mammon input from itself; extraDependencies keeps the pinned source in the system closure,
# so the nightly update finds it in the store.
{ mammon, lib, pkgs, ... }:
let
  guardedPorts = [ 3333 18080 18081 18083 18089 37888 37889 ];
  reachable = "ReachableAddresses "
    + lib.concatMapStringsSep ", " (port: "reject *:${toString port}") guardedPorts
    + ", accept *:*";
in
{
  imports = [
    mammon.nixosModules.mammon
    mammon.nixosModules.haveno-daemon
    mammon.nixosModules.bisq-daemon
  ];

  services.mammon = {
    enable = true;
    # Live (owner's decision, 2026-12-11: supervised real-money trades, at most $150 each):
    # the engine's decisions are carried out with real coins, each after the owner's
    # approval on the dashboard. Until the owner runs `mammonctl live-confirm` for this
    # config, the service runs on paper instead.
    mode = "live";
    settings.live.enabled = true;
    settings.live.approve_each = true;
    # Owner, 2026-12-28: one profitable trade may start without approval (a
    # BasicSwap pair at 22:33 the night before lapsed unapproved). Counted over
    # the whole audit log; after it every trade waits for approval again.
    settings.live.auto_trades = 1;
    dashboardBind = "127.0.0.1:8787";
    # Sign in once a month: the panel is reached only through an SSH tunnel, and sessions
    # are kept across restarts (dashboard.sessions beside the token).
    settings.dashboard.session_hours = 720;
    # Hand trades from the command line (owner's decision, 2026-12-11: real-money trades,
    # supervised, at most $150 a trade): `mammonctl haveno-sell --xmr ... --live`, each
    # with a typed confirmation. The cap is about $150 at that day's price.
    settings.hand_trades.enabled = true;
    # 2026-12-26 the owner set trades to at most $100 ("zrobmy do 100 USD"): about $100 at
    # that day's price. Raised by the owner only, by editing this line.
    settings.caps.max_trade_btc = "0.00210000";
    # BasicSwap pairs (owner's decision, 2026-12-26): the client runs on the nuc
    # (hosts/nuc/basicswap.nix), whose reverse tunnel puts its API on this host's loopback.
    settings.live.basicswap_endpoint = "http://127.0.0.1:12700";
    settings.live.basicswap_password_file = "/run/credentials/mammon.service/basicswap-api-password";
    tor.enable = true;
    tor.extraConfig = reachable;
    settings.venues.haveno = {
      enabled = true;
      endpoint = "http://127.0.0.1:9998";
      password_file = "/run/credentials/mammon.service/haveno-api-password";
    };
    # Bisq's XMR offers, read-only through the daemon below. Its API is on 9988 because the
    # Haveno daemon has 9998.
    settings.venues.bisq = {
      enabled = true;
      endpoint = "http://127.0.0.1:9988";
      password_file = "/run/credentials/mammon.service/bisq-api-password";
    };
    # BasicSwap's public order book, read-only: one HTTPS GET a minute. Nothing
    # there can be taken from here; that would need its client and wallets.
    settings.venues.basicswap.enabled = true;
    # Risk pricing, owner 2026-12-27: BasicSwap makers at 90% assumed
    # reliability (default 70%). No extra margin on top: a pair is taken when
    # its score is positive, at the ideal, capped and executable size, after
    # fees and the time and failure penalties ("compute the cost and risk - if
    # profitable then it's all good"). A failed atomic swap refunds; the cost is
    # the locked time and fees. Every pair is still approved on the dashboard.
    settings.venues.basicswap.prior_reliability_bps = 9000;
    settings.trading.min_edge_bps = 0;
    # Owner, 2027-01-02: "if profit is above 0 then we should do it (after fees,
    # including risk of refund fee)". The score keeps the fees and the expected
    # refund cost (p_fail x the failed swap's chain fees); the time and
    # unreliability penalties, which were a margin rather than a cost, are off.
    settings.risk.time_penalty_bps_per_hour = 0;
    settings.risk.unreliability_penalty_bps = 0;
    # Poloniex's and Kraken's public XMR/BTC order books, read-only, to measure
    # what an account there would be worth. There is no account, and Kraken's
    # XMR markets are closed to EEA clients: pairs with these are hypothetical.
    settings.venues.poloniex.enabled = true;
    settings.venues.kraken.enabled = true;
    # Reference prices every 5 s instead of 30, so the live page moves with the market. Each
    # source is one small public request; CoinGecko alone is asked once a minute, by the bot's
    # own rule for it. A source that hangs is given up on after 4 s.
    settings.reference.poll_interval_secs = 5;
    settings.reference.timeout_secs = 4;
    # Hyperliquid's XMR and BTC perpetuals, read-only: prices, funding and how
    # much of the XMR book stands near the mid, so that the report can price a
    # hedge that is never placed. Two public POSTs a minute; no account, no
    # key, no order.
    settings.hyperliquid.enabled = true;
    # What the funnel pretends to hold while no wallet is attached.
    # The working capital as of 2026-12-26: the owner paid an invoice from the hot BTC wallet
    # and moved all XMR out (0.4113 swept from the Haveno wallet, the hot BTC swapped to XMR),
    # leaving 1,073 sats. The BasicSwap client on the nuc is to be funded with about $100 a
    # side; its entry goes here once it is. Paper mode starts from these at every start.
    # What each venue holds, 2026-12-27: the BasicSwap client on the nuc
    # (funded by the owner 2026-12-26) and the hot wallet's change.
    settings.observe.assumed_inventory = [
      { venue = "basicswap"; btc = "0.00230000"; xmr = "0.247081866870"; }
      { venue = "eigenwallet"; btc = "0.00003073"; }
    ];
    credentials.haveno-api-password = "/etc/mammon-secrets/haveno-api-password";
    credentials.bisq-api-password = "/etc/mammon-secrets/bisq-api-password";
    credentials.basicswap-api-password = "/etc/mammon-secrets/basicswap-api-password";
  };

  services.haveno-daemon = {
    enable = true;
    apiPasswordFile = "/etc/mammon-secrets/haveno-api-password";
    xmrNode = "https://node.silkmoney.net";
    useTorForXmr = "off";
    extraArgs = [
      "--torrcFile=${pkgs.writeText "haveno-torrc" "${reachable}\n"}"
      "--torrcOptions=NumCPUs 1"
    ];
  };
  # A JVM, a wallet process and a Tor client: never in the way of what else the host runs.
  systemd.services.haveno-daemon.serviceConfig = {
    CPUQuota = "200%";
    CPUWeight = 20;
    Nice = 10;
    MemoryMax = "6G";
  };

  services.bisq-daemon = {
    enable = true;
    # The owner read Bisq's User Agreement and accepted it (2026-12-10).
    acceptTerms = true;
    apiPasswordFile = "/etc/mammon-secrets/bisq-api-password";
    apiPort = 9988;
    nodePort = 9989;
    extraArgs = [
      # Bitcoin peers through Tor only, whatever the daemon would otherwise choose.
      "--useTorForBtc=true"
      "--torrcFile=${pkgs.writeText "bisq-torrc" "${reachable}\n"}"
      "--torrcOptions=NumCPUs 1"
    ];
  };
  # A JVM and a Tor client, held back like the Haveno daemon. More memory than that one: Bisq
  # keeps the DAO's whole state in a 4 GB heap (the module's default; with 2 GB its first
  # start here ran out).
  systemd.services.bisq-daemon.serviceConfig = {
    CPUQuota = "200%";
    CPUWeight = 20;
    Nice = 10;
    MemoryMax = "8G";
  };

  system.extraDependencies = [ mammon.outPath ];

  # The BasicSwap client runs on the nuc (hosts/nuc/basicswap.nix); the nuc holds a reverse
  # tunnel so its API answers on this host's 127.0.0.1:12700. This user can do nothing else:
  # no shell, no TTY, and only that one listening port.
  users.users.bsxtunnel = {
    isSystemUser = true;
    group = "bsxtunnel";
    shell = "${pkgs.shadow}/bin/nologin";
    openssh.authorizedKeys.keys = [
      ''restrict,port-forwarding,permitlisten="127.0.0.1:12700" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO/rTQUvWAmQFehEYz5L8xmtPlcLx7EeiowENHplCF0Z nuc basicswap tunnel''
    ];
  };
  users.groups.bsxtunnel = { };
  services.openssh.extraConfig = ''
    Match User bsxtunnel
      AllowTcpForwarding remote
      PermitTTY no
      X11Forwarding no
      AllowAgentForwarding no
      PermitOpen none
  '';
}
