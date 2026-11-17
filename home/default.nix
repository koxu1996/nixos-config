{ config, lib, pkgs, nixpkgs, tbsm, linux-passkey, ... }:

let
  # linux-passkey's browser extension: passkeys go to the daemon over D-Bus
  # (native messaging host), as a built-in authenticator instead of a USB key.
  passkey = linux-passkey.packages.${pkgs.stdenv.hostPlatform.system};
  passkeyHost = "io.github.koxu1996.linux_passkey.json";

  # Claude Code ahead of nixos-unstable: the release manifest from nixpkgs master
  # (claude-code-manifest.json). Ignored once nixpkgs has that version or newer, so
  # delete the file then.
  claudeManifest = lib.importJSON ./claude-code-manifest.json;
  claude-code =
    if lib.versionOlder pkgs.claude-code.version claudeManifest.version
    then pkgs.claude-code.override { manifest = claudeManifest; }
    else pkgs.claude-code;
in
{
  home.username = "andrew";
  home.homeDirectory = "/home/andrew";

  home.packages = with pkgs; [
    fastfetch
    #hyprland # We already have it in system packages...
    hyprpaper
    firefox
    # No welcome / first-run screen: the profile is not persisted, so every boot is a first run.
    # --load-extension: the linux-passkey extension (unpacked, fixed id).
    (brave.override { commandLineArgs = "--no-first-run --load-extension=${passkey.browser-extension}/chromium"; })
    fzf
    gh # GitHub CLI.
    localsend # AirDrop-like sharing with phones and other computers on the LAN (port 53317; the firewall is off).
    pwvucontrol
    xeyes
    cool-retro-term # CRT-style terminal emulator.
    libnotify
    hack-font
    signal-desktop
    rclone
    slurp
    wl-clipboard
    grim
    sxiv
    gimp
    fzf
    ripgrep
    btop # Resource monitor.
    obs-studio
    kubectl
    #rustup # system-trusted CAs now work by setting CARGO_HTTP_PROXY_CAINFO - see rust-lang/cargo#15376 (closed).
    cargo # It works with devpeek proxy!
    rustfmt # Cargo formatter.
    rustc
    buf # Required to compile `gevulot-rs`.
    protobuf # Required to compile `gevulot-rs`.
    mold # Modern linker.
    git-revise
    libreoffice
    kdePackages.okular
    kubernetes-helm
    kdePackages.ark
    sshfs
    difftastic
    file
    monero-gui
    deno
    zed-editor
    parallel
    claude-code
    imagemagick
    opencode
    (callPackage ./gitkay/package.nix { }) # gitk, but okay: native Wayland history viewer (home/gitkay).
    herdr # Agent multiplexer; persistent server, other machines over SSH (herdr machine add).
    mosh # EXPERIMENTAL: `mosh nixvps` (only nixvps runs mosh-server); trying it against plain SSH.
    dhcpcd # Manual DHCP (`sudo dhcpcd <iface>`), e.g. USB Ethernet; the daemon stays off on nixAir (iwd does Wi-Fi DHCP).
    # Port knocking client: `knock HOST PORT1 PORT2 ...` (ports tried in order, 1 s timeout each).
    (writeShellScriptBin "knock" ''
      host=$1; shift
      exec ${netcat-openbsd}/bin/nc -z -w1 "$host" "$@"
    '')
  ] ++ lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [
    # Not built for aarch64 (nixAir).
    tor-browser
    bazecor
  ];

  # The extension's native messaging host for Brave.
  home.file.".config/BraveSoftware/Brave-Browser/NativeMessagingHosts/${passkeyHost}".source =
    "${passkey.default}/etc/chromium/native-messaging-hosts/${passkeyHost}";

  # LibreWolf: Firefox with privacy defaults (uBlock Origin built in, no telemetry).
  # Profile in ~/.librewolf, deliberately not persisted: wiped on every boot.
  programs.librewolf = {
    enable = true;
    # linux-passkey extension: force-installed by policy (so it comes back after the
    # wipe, with its site access granted), unsigned, hence no signature check.
    nativeMessagingHosts = [ passkey.default ];
    policies.ExtensionSettings."linux-passkey@koxu1996" = {
      installation_mode = "force_installed";
      install_url = "file://${passkey.browser-extension}/linux-passkey.xpi";
    };
    settings."xpinstall.signatures.required" = false;
    # Google as the default search (LibreWolf ships DuckDuckGo). Defined here in full, as
    # LibreWolf may drop Google from its built-in engines; force: the search settings file
    # is overwritten on each switch.
    profiles.default.search = {
      force = true;
      default = "google";
      engines.google = {
        name = "Google";
        urls = [{
          template = "https://www.google.com/search";
          params = [{ name = "q"; value = "{searchTerms}"; }];
        }];
        icon = "https://www.google.com/favicon.ico";
        definedAliases = [ "@g" ];
      };
    };
  };

  programs.vscode = {
    enable = true;
    package = pkgs.vscode.fhs; # FHS required for CodeLLDB.
    profiles.default.extensions = with pkgs.vscode-extensions; [
      rust-lang.rust-analyzer
      vadimcn.vscode-lldb
      denoland.vscode-deno
    ];
  };

  home.stateVersion = "24.11";

  home.pointerCursor = {
    enable = true;
    package = pkgs.phinger-cursors;
    name = "phinger-cursors-light";
    size = 24;
    gtk.enable = true;
    x11.enable = true;
  };

  # Let home Manager install and manage itself.
  programs.home-manager.enable = true;

  programs = {
    # No welcome / what's-new popup: its "seen" mark lives in ~/.local/state/lazygit,
    # which is not persisted, so every boot would show it again.
    lazygit = {
      enable = true;
      settings.disableStartupPopups = true;
    };
    zsh = {
      enable = true;
      enableCompletion = true;
      history.path = "$HOME/.local/state/zsh/.zsh_history";
      autosuggestion = {
        enable = false;
      };
      oh-my-zsh = {
        enable = true;
        plugins = [ "tmux" "kubectl" "fzf" ];
      };
      sessionVariables = {
        ZSH_TMUX_AUTOSTART = "true";
        ZSH_TMUX_AUTOCONNECT = "false";
        FZF_DEFAULT_COMMAND = "rg";
      };
      # No tmux inside a herdr pane: herdr spots agents (Claude, …) among the pane's own
      # processes, and under tmux they run beneath the tmux server instead. Before oh-my-zsh.
      initContent = lib.mkOrder 550 ''
        [[ -n $HERDR_ENV ]] && ZSH_TMUX_AUTOSTART=false
      '';
      shellAliases = {
        lg = "lazygit";
        gitk = "gitkay"; # Muscle memory: gitkay replaces gitk (plain git, not gitFull).
      };
    };
  };

  # Helper for discovering nix packages.
  # NOTE: Does NOT seem to work...
  #programs.command-not-found.enable = true;

  imports = [
    ./pkee.nix
    ./options.nix
    ./look
    ./hyprland.nix
    tbsm.homeManagerModules.tbsm
    ./pixma-scan.nix # `pixma-scan <format> <resolution> <output>` scan helper.
    ./nixos-update.nix # `nixos-update`: pull ~/nixos and switch (the snowflake menu's "Update system").
    ./yazi.nix # yazi, also as the file chooser (Open / Save dialogs) through termfilechooser.
    ./thunderbird.nix # Thunderbird + pre-configured kontakt@brosoft.xyz account.
    ./gpg-tools.nix # `gpg-load` + `tgpg`: KeePass-backed RAM-only GPG keyring.
    ./agent-usage # Omarchy's AI agent usage panel in the bar + OpenCode Zen balance.
  ];

  programs.agent-usage = {
    enable = true;
    # Per-machine snapshots (<hostname>.json) merge into one set of totals; the Zen
    # funding list lives here too, so every machine sees the same one.
    syncDir = "~/Sync/agent-usage";
    syncthingFolder = "~/Sync";
  };
  tbsm = {
    enable = true;
    defaultSession = "Hyprland";
    sessions = [
      {
        Name = "Hyprland";
        Comment = "An intelligent dynamic tiling Wayland compositor";
        Exec = "${pkgs.hyprland}/bin/start-hyprland";
        Type = "Application";
        DesktopNames = "Hyprland";
        Keywords = "tiling;wayland;compositor;";
      }
    ];
  };

  #fonts.fontconfig.enable = true;

  home.file.".config/hypr/hyprpaper.conf".text = ''
    splash = false
    ipc = on

    wallpaper {
      monitor =
      path = ${config.my.wallpaper}
    }
  '';

  programs.git = {
    enable = true;
    settings.user = {
      # Matches the Google CLA (OpenSK contributions) and GitHub; the signing
      # key carries both this and andrzej1_1@o2.pl as UIDs.
      email = "koxu1996@gmail.com";
      name = "Andrzej Broński";
    };
    signing.key = "BF713D7A7BCEF5DC"; # personal default (andrzej1_1@o2.pl / koxu1996@gmail.com)
    signing.signByDefault = true; # Auto-sign every commit (commit.gpgsign).

    # P11 work identity: auto-switch email + signing key for any repo whose path
    # starts with ~/Downloads/tmp/p11 (e.g. p11-pillar-v0). Personal identity
    # stays the default everywhere else.
    includes = [
      {
        condition = "gitdir:~/Downloads/tmp/p11*/";
        contents = {
          user.email = "ab@projecteleven.com";
          user.signingkey = "6550D9BB6997F292F57A861802963296A5FABF6D";
        };
      }
    ];

    # Plain git: gitFull was only here for gitk, which gitkay replaces (home/gitkay).
    package = pkgs.git;
  };

  # GPG + agent so the signing key's passphrase can be entered and cached.
  # Without a pinentry, both `gpg --import` and commit signing fail with
  # "No pinentry". pinentry-qt is a GUI popup that also works inside lazygit.
  programs.gpg.enable = true;
  services.gpg-agent = {
    enable = true;
    pinentry.package = pkgs.pinentry-qt;
    defaultCacheTtl = 28800; # 8h — don't retype the passphrase every commit.
    maxCacheTtl = 28800;
  };

  programs.hyprlock = {
    enable = true;
    settings = {
      general = {
        hide_cursor = true;
      };
      animations.enabled = false;
      background = [
        {
          monitor = "";
          path = config.my.wallpaper;
          blur_passes = 2; # 0 disables blurring
          blur_size = 7;
          noise = 1.17e-2;
        }
      ];
      input-field = {
        monitor = "";
        size = "200,50";
        outline_thickness = 2;
        dots_size = 0.2; # Scale of input-field height, 0.2 - 0.8
        dots_spacing = 0.35; # Scale of dots' absolute size, 0.0 - 1.0
        dots_center = true;
        outer_color = "rgba(0, 0, 0, 0)";
        inner_color = "rgba(0, 0, 0, 0.2)";
        font_color = "rgb(111, 45, 104)";
        fade_on_empty = false;
        rounding = -1;
        check_color = "rgb(30, 107, 204)";
        placeholder_text = ''<i><span foreground="##cdd6f4">Input Password...</span></i>'';
        hide_input = false;
        position = "0, -100";
        halign = "center";
        valign = "center";
      };
    };
  };
}
