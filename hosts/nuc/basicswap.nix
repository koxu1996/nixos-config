# BasicSwap client for mammon's BasicSwap legs (owner's decision, 2026-12-26: "robmy arbitrage
# na basicswap", client on the nuc). mammon on nixvps only ever takes offers others published
# (its README's hard constraint 1); nothing here creates offers.
#
#   - Bitcoin: BasicSwap's own pruned bitcoind 29.4 (BasicSwap 0.19.5 names 29.4 as its
#     legacy version; nixpkgs' 32.x is newer than it is written against). It fetches blocks
#     from the full node on this box (bitcoind.nix, which listens on 127.0.0.1 only) and
#     relays through normal outbound peers. BasicSwap binds it to loopback itself (-bind;
#     listen=0 next to that stops bitcoind).
#   - Monero: the archive node on this box (monero.nix), RPC on 127.0.0.1:18081;
#     BasicSwap runs only monero-wallet-rpc.
#   - Particl: BasicSwap's own particld, for the order book (SMSG); no PART needed.
#   - API: 127.0.0.1:12700 with HTTP Basic auth, reachable from nixvps only through a
#     reverse SSH tunnel to nixvps' loopback (user bsxtunnel there, port-forwarding only).
#
# State, wallets and swap records in /var/lib/basicswap (persisted). Secrets, made on the box,
# never in this repo: /persist/secrets/basicswap-api-password, /persist/secrets/basicswap-tunnel-key.
# prepare writes the Particl recovery phrase to /var/lib/basicswap/prepare.log (mode 600): the
# owner backs it up and deletes the file.
#
#   sudo systemctl status basicswap basicswap-tunnel
#   sudo journalctl -u basicswap -f
{ lib, pkgs, ... }:
let
  dataDir = "/var/lib/basicswap";
  bitcoind = pkgs.bitcoind.overrideAttrs (o: {
    version = "29.4";
    # Pinned to the hash in the release's signed SHA256SUMS (also mammon's nix/rig/bsx).
    src = pkgs.fetchurl {
      url = "https://bitcoincore.org/bin/bitcoin-core-29.4/bitcoin-29.4.tar.gz";
      sha256 = "50e825c24316f7f8d24bfc953fbe95c16a14b56f2adee7e7728e35aeab094f3a";
    };
    preUnpack = "";
    doCheck = false;
    doInstallCheck = false;
  });
  basicswap = pkgs.basicswap.override { inherit bitcoind; };
  env = {
    BITCOIN_VERSION = "29.4";
    BTC_PORT = "8433"; # Not 8333: the full node holds that on loopback.
    XMR_RPC_HOST = "127.0.0.1";
    XMR_RPC_PORT = "18081";
    XMR_MANAGE_DAEMON = "false";
    CHECK_FOR_BSX_UPDATES = "false";
    HOME = dataDir;
  };
  prepare = pkgs.writeShellScript "basicswap-prepare-once" ''
    set -eu
    if [ -f ${dataDir}/basicswap.json ]; then
      exit 0
    fi
    height=$(${pkgs.curl}/bin/curl -sf http://127.0.0.1:18081/get_height | ${pkgs.jq}/bin/jq -r .height)
    umask 077
    ${basicswap}/bin/basicswap-prepare --datadir=${dataDir} --withcoins=bitcoin,monero \
      --xmrrestoreheight="$height" --client-auth-password \
      < "$CREDENTIALS_DIRECTORY/api-password" > ${dataDir}/prepare.log 2>&1
    conf=${dataDir}/bitcoin/bitcoin.conf
    {
      echo "# added by hosts/nuc/basicswap.nix"
      echo "addnode=127.0.0.1:8333"
      echo "dbcache=2000"
    } >> "$conf"
  '';
in
{
  users.users.basicswap = {
    isSystemUser = true;
    group = "basicswap";
    home = dataDir;
  };
  users.groups.basicswap = { };

  environment.persistence."/persist".directories = [
    {
      directory = dataDir;
      user = "basicswap";
      group = "basicswap";
      mode = "0700";
    }
  ];

  systemd.services.basicswap = {
    description = "BasicSwap client (taker legs for mammon)";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" "monero.service" "bitcoind-main.service" ];
    wants = [ "network-online.target" ];
    environment = env;
    serviceConfig = {
      User = "basicswap";
      Group = "basicswap";
      WorkingDirectory = dataDir;
      LoadCredential = [ "api-password:/persist/secrets/basicswap-api-password" ];
      ExecStartPre = prepare;
      ExecStart = "${basicswap}/bin/basicswap-run --datadir=${dataDir}";
      # Children (particld, bitcoind, monero-wallet-rpc) flush their state on stop.
      KillMode = "mixed";
      TimeoutStartSec = "infinity";
      TimeoutStopSec = "10min";
      # basicswap-run exits 0 even when a coin fails to start.
      Restart = "always";
      RestartSec = "60s";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      ReadWritePaths = [ dataDir ];
    };
    unitConfig.RequiresMountsFor = [ dataDir ];
  };

  # mammon on nixvps reaches the API through nixvps' loopback.
  systemd.services.basicswap-tunnel = {
    description = "Reverse SSH tunnel: nixvps 127.0.0.1:12700 -> BasicSwap API";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      ExecStart = lib.concatStringsSep " " [
        "${pkgs.openssh}/bin/ssh -N -T"
        "-i /persist/secrets/basicswap-tunnel-key"
        "-o IdentitiesOnly=yes -o ExitOnForwardFailure=yes"
        "-o ServerAliveInterval=30 -o ServerAliveCountMax=3"
        "-o StrictHostKeyChecking=yes"
        "-o UserKnownHostsFile=${pkgs.writeText "nixvps-known-hosts" "152.53.157.65 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPXUwqezo+zFhGRaPmcNVa8EoFl1fs/iltI+ZS24FW8P\n"}"
        "-R 127.0.0.1:12700:127.0.0.1:12700"
        "bsxtunnel@152.53.157.65"
      ];
      Restart = "always";
      RestartSec = "30s";
    };
  };
}
