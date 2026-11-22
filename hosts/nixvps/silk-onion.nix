# Copied from silk-eigen-v3 nix/host/onion.nix (RFC 0012); keep in sync there.
# silkmoney.net as a Tor v3 onion service (RFC 0012), for the production host.
#
# The host's own NixOS configuration lives on the host, not in this repo; it
# takes this module from the flake:
#
#   imports = [ silk.nixosModules.onion-service ];
#   silk.onion.enable = true;
#
# One onion service, port 80, forwarded to the ingress controller on the host.
# No TLS: the onion address authenticates the server. The ingress routes the
# onion hostname's paths to the same services as the subdomains
# (k8s/onion/onion-ingress.yaml).
#
# The key is a host secret, installed by hand and never in git or the Nix
# store: the mkp224o output directory, copied whole to `keyDir` (see
# wiki/ops/onion.md). Tor regenerates the public key and the hostname from the
# secret key; `silk-onion-hostname` checks the regenerated hostname against the
# installed one, so a key and a hostname from different searches fail loudly,
# and publishes the hostname (public by nature) at /run/silk-onion/hostname for
# the ingress script.
#
# Installing a key does NOT publish it. The Onion-Location header is a separate
# setting (the `silk-onion` ConfigMap), off unless set.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.silk.onion;
  onion = config.services.tor.relay.onionServices.silkmoney;
in
{
  options.silk.onion = {
    enable = lib.mkEnableOption "the silkmoney.net onion service (RFC 0012)";

    keyDir = lib.mkOption {
      # A string, not a path: a path literal would copy the key into the
      # world-readable store.
      type = lib.types.str;
      default = "/var/lib/silk-secrets/onion";
      description = ''
        The mkp224o output directory for the onion key: `hs_ed25519_secret_key`,
        `hs_ed25519_public_key` and `hostname`. Root-owned, mode 0700 (the secret
        key 0400). Never in git, never in the Nix store.
      '';
    };

    target = {
      addr = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        description = "Where the ingress controller answers plain HTTP on the host.";
      };
      port = lib.mkOption {
        type = lib.types.port;
        default = 80;
        description = "The ingress controller's HTTP port on the host.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    services.tor = {
      enable = true;
      # A service, not a client or a relay: no SOCKS port, no ORPort.
      relay.onionServices.silkmoney = {
        version = 3;
        secretKey = "${cfg.keyDir}/hs_ed25519_secret_key";
        map = [
          {
            port = 80;
            target = { inherit (cfg.target) addr port; };
          }
        ];
      };
    };

    systemd.services.silk-onion-hostname = {
      description = "Check the onion key against its hostname and publish the hostname";
      after = [ "tor.service" ];
      requires = [ "tor.service" ];
      partOf = [ "tor.service" ];
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.coreutils ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        RuntimeDirectory = "silk-onion";
        RuntimeDirectoryMode = "0755";
      };
      script = ''
        set -eu
        derived=${lib.escapeShellArg onion.path}/hostname
        installed=${lib.escapeShellArg cfg.keyDir}/hostname
        # Tor writes the hostname from the secret key shortly after it starts.
        for _ in $(seq 60); do [ -s "$derived" ] && break; sleep 1; done
        [ -s "$derived" ] || { echo "tor wrote no hostname at $derived" >&2; exit 1; }
        [ -s "$installed" ] || { echo "no hostname at $installed: install the whole mkp224o directory" >&2; exit 1; }
        if [ "$(tr -d '[:space:]' < "$derived")" != "$(tr -d '[:space:]' < "$installed")" ]; then
          echo "onion key and hostname disagree: tor derives $(cat "$derived"), $installed says $(cat "$installed")" >&2
          exit 1
        fi
        install -m 0644 "$derived" /run/silk-onion/hostname
        echo "onion service: $(cat /run/silk-onion/hostname)"
      '';
    };
  };
}
