# floki: FlokiNET Iceland VPS II (2 vCPU, 2 GB RAM, 50 GB, 2 TB/month). Runs:
#   - router.silkmoney.net: the Silk Router (tor bridge + websocat + caddy), silk-router module;
#   - node.silkmoney.net: the public face of the Monero archive node on nuc, reached over
#     Tailscale (silk-monerod-front: caddy proxy, 2 MB/s cap, monthly traffic guard).
# DNS for both: Cloudflare, DNS only (no proxy). Install: nixos-anywhere from nuc; later:
#   nixos-rebuild switch --flake .#floki --target-host andrew@floki --build-host nuc --use-remote-sudo
{ lib, modulesPath, silk, ... }:
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ./disko.nix
    silk.nixosModules.silk-router
    silk.nixosModules.silk-monerod-front
  ];

  boot.loader.grub.enable = true; # BIOS; disko points GRUB at /dev/vda.
  boot.loader.grub.configurationLimit = 5; # 20 GB disk.
  boot.initrd.availableKernelModules = [ "virtio_pci" "virtio_blk" "virtio_scsi" "virtio_net" "ata_piix" "sr_mod" ];

  networking.hostName = "floki";
  networking.usePredictableInterfaceNames = false; # eth0, as FlokiNET's network expects.
  networking.useNetworkd = true;
  networking.useDHCP = false;
  systemd.network.networks."10-eth0" = {
    matchConfig.Name = "eth0";
    address = [ "185.219.128.240/24" "2a06:1700:2:665::eb03:e220/64" ];
    routes = [
      { Gateway = "185.219.128.1"; }
      { Gateway = "2a06:1700:2::1"; GatewayOnLink = true; } # Gateway is outside the /64.
    ];
    networkConfig.IPv6AcceptRA = false;
  };
  networking.nameservers = [ "9.9.9.9" "149.112.112.112" "2620:fe::fe" ];

  services.openssh = {
    enable = true;
    settings = { PasswordAuthentication = false; KbdInteractiveAuthentication = false; PermitRootLogin = "no"; };
  };
  users.mutableUsers = false;
  users.users.root.hashedPassword = "!";
  users.users.andrew = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    hashedPassword = "!";
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOBNgSP/ZOH+K/xITHoFBxXcf2ykz60GEztt/YXsP6tH"
    ];
  };
  security.sudo.wheelNeedsPassword = false;
  nix.settings.trusted-users = [ "@wheel" ]; # nixos-rebuild --target-host from nuc/laptops.
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.gc = { automatic = true; dates = "weekly"; options = "--delete-older-than 14d"; };
  nix.channel.enable = false;

  # Joins the tailnet once by hand (tailscale up with an auth key); the node front reaches
  # nuc's restricted RPC over it.
  services.tailscale.enable = true;

  zramSwap.enable = true; # 2 GB RAM.
  services.earlyoom.enable = true;

  services.silk-router = {
    enable = true;
    domain = "router.silkmoney.net";
    acmeEmail = "ops@silkmoney.net";
    monthlyLimit = "800 GBytes"; # tor's own accounting; the host total is guarded below.
    limits.connectionsPerIp = 8; # Shared firewall limit with the node front (same source IP rules).
  };

  services.silk-monerod-front = {
    enable = true;
    domain = "node.silkmoney.net";
    acmeEmail = "ops@silkmoney.net";
    upstream = "100.94.234.59:18089"; # nuc's Tailscale IP, restricted RPC.
    upstreamInterface = "tailscale0";
    rateLimit = 2 * 1000 * 1000; # bytes/s (2 MB/s)
    monthlyBudgetGB = 1700; # whole uplink, rx+tx, of the 2 TB plan.
    maxConnectionsPerIp = 8;
  };

  system.stateVersion = "26.11";
}
