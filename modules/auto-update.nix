# Unattended updates: a timer bumps the flake inputs (nixpkgs and friends), builds this host
# and installs the result, with `switch` (live at once) or `boot` (from the next boot).
# Nothing changes when an input doesn't evaluate or build: the old system stays.
#
# Two sources:
# - `repo`: this repository checked out on the host (the desktops). The updated lock is
#   written back to its flake.lock only after the build succeeded, so a manual rebuild
#   uses the same inputs (commit it as usual).
# - `flake`: a remote flake (GitHub). The lock there is never written: the bumped inputs
#   are --override-input'ed on top of it.
#
# The build runs as andrew (his repository, his SSH agent for private inputs, as a manual
# rebuild); only installing the result runs as root.
#
#   systemctl start nixos-auto-update      # run now
#   journalctl -u nixos-auto-update        # what the last run did
{ config, lib, pkgs, options, ... }:

let
  cfg = config.autoUpdate;
  host = config.networking.hostName;
  attr = "nixosConfigurations.${host}.config.system.build.toplevel";
  flags = lib.escapeShellArgs cfg.extraFlags;

  build = pkgs.writeShellScript "nixos-auto-update-build" (
    ''
      set -euo pipefail
      out="$RUNTIME_DIRECTORY/system"
    ''
    + (
      if cfg.repo != null then ''
        repo=${lib.escapeShellArg cfg.repo}
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        cp "$repo/flake.lock" "$tmp/before.lock"
        nix flake update ${lib.escapeShellArgs cfg.inputs} --flake "$repo" \
          --output-lock-file "$tmp/flake.lock"
        nix build --no-link --print-out-paths --no-write-lock-file \
          --reference-lock-file "$tmp/flake.lock" ${flags} "$repo#${attr}" > "$out"
        # Keep the new lock, unless flake.lock was edited during the build.
        if cmp -s "$repo/flake.lock" "$tmp/before.lock"; then
          cp "$tmp/flake.lock" "$repo/flake.lock"
        fi
      '' else ''
        nix build --no-link --print-out-paths --refresh --no-write-lock-file \
          ${lib.concatMapStringsSep " " (i: "--override-input ${i} ${lib.escapeShellArg cfg.inputUrls.${i}}") cfg.inputs} \
          ${flags} ${lib.escapeShellArg "${cfg.flake}#${attr}"} > "$out"
      ''
    )
  );

  # As root: make the build the system profile and activate it.
  install = pkgs.writeShellScript "nixos-auto-update-install" ''
    set -euo pipefail
    new=$(cat "$RUNTIME_DIRECTORY/system")
    profile=/nix/var/nix/profiles/system
    # boot: done once it's the boot default. switch: once it runs.
    if [ "$(readlink -f ${if cfg.operation == "boot" then "\"$profile\"" else "/run/current-system"})" = "$new" ]; then
      echo "already up to date: $new"
      exit 0
    fi
    if [ "$(readlink -f "$profile")" != "$new" ]; then
      ${config.nix.package}/bin/nix-env -p "$profile" --set "$new"
    fi
    "$new/bin/switch-to-configuration" ${cfg.operation}
    touch "$RUNTIME_DIRECTORY/changed"
  '';

  notify = summary: body: ''
    ${pkgs.libnotify}/bin/notify-send -a "NixOS" ${lib.escapeShellArg summary} ${lib.escapeShellArg body}
  '';
  # andrew's session (%U would be root's UID in a system unit, whatever User= says).
  uid = toString (if config.users.users.andrew.uid != null then config.users.users.andrew.uid else 1000);
  session = {
    SSH_AUTH_SOCK = "/run/user/${uid}/ssh-agent";
    DBUS_SESSION_BUS_ADDRESS = "unix:path=/run/user/${uid}/bus";
  };
in
{
  options.autoUpdate = with lib; {
    enable = mkEnableOption "unattended flake updates";
    repo = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Local checkout of this flake to update (its flake.lock is rewritten).";
    };
    flake = mkOption {
      type = types.str;
      default = "github:koxu1996/nixos-config";
      description = "Remote flake, used when `repo` is null.";
    };
    inputs = mkOption {
      type = types.listOf types.str;
      default = [ "nixpkgs" ];
      description = "Inputs to bump. Everything else stays at its locked revision.";
    };
    inputUrls = mkOption {
      type = types.attrsOf types.str;
      default = {
        nixpkgs = "github:NixOS/nixpkgs/nixos-unstable";
        home-manager = "github:nix-community/home-manager";
        sops-nix = "github:Mic92/sops-nix";
      };
      description = "Where the bumped inputs come from (remote flakes only; flake.nix's URLs).";
    };
    extraFlags = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Extra `nix build` flags.";
    };
    operation = mkOption {
      type = types.enum [ "switch" "boot" ];
      default = "boot";
      description = "`switch`: live at once. `boot`: from the next boot.";
    };
    dates = mkOption {
      type = types.str;
      default = "weekly";
      description = "systemd OnCalendar.";
    };
    onACPowerOnly = mkOption {
      type = types.bool;
      default = false;
      description = "Skip runs on battery (a nixpkgs bump rebuilds the Asahi kernel).";
    };
    notify = mkOption {
      type = types.bool;
      default = false;
      description = "Desktop notifications to andrew: update installed, or failed.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      systemd.services.nixos-auto-update = {
        description = "Update flake inputs, build and install this system";
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        # A switch must not stop or restart this unit while it runs the switch.
        restartIfChanged = false;
        stopIfChanged = false;
        unitConfig = lib.mkMerge [
          (lib.mkIf cfg.onACPowerOnly { ConditionACPower = true; })
          (lib.mkIf cfg.notify { OnFailure = "nixos-auto-update-failed.service"; })
        ];
        path = [ config.nix.package pkgs.git pkgs.openssh pkgs.coreutils pkgs.diffutils ];
        environment = session;
        serviceConfig = {
          Type = "oneshot";
          User = "andrew";
          RuntimeDirectory = "nixos-auto-update";
          Nice = 19;
          IOSchedulingClass = "idle";
          ExecStart = build;
          # `+`: as root.
          ExecStartPost = [ "+${install}" ]
            ++ lib.optional cfg.notify (pkgs.writeShellScript "nixos-auto-update-notify" ''
              [ -e "$RUNTIME_DIRECTORY/changed" ] || exit 0
              ${notify "System zaktualizowany"
                (if cfg.operation == "boot" then "Nowa wersja wejdzie po restarcie." else "Nowa wersja działa.")}
            '');
        };
      };

      systemd.timers.nixos-auto-update = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = cfg.dates;
          Persistent = true; # a run missed while off happens at the next boot
          RandomizedDelaySec = "1h";
        };
      };

      systemd.services.nixos-auto-update-failed = lib.mkIf cfg.notify {
        description = "Tell andrew the automatic update failed";
        environment = session;
        serviceConfig = {
          Type = "oneshot";
          User = "andrew";
          ExecStart = pkgs.writeShellScript "nixos-auto-update-failed" (
            notify "Aktualizacja systemu nie powiodła się" "journalctl -u nixos-auto-update"
          );
        };
      };
    }
    # Persistent= needs the timer's last-run stamp, which the root rollback would erase.
    (lib.optionalAttrs (options ? environment.persistence) {
      environment.persistence."/persist".directories = [ "/var/lib/systemd/timers" ];
    })
  ]);
}
