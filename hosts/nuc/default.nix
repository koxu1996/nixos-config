# nuc — headless x86_64 server on the home LAN, idle for now (waiting for work).
# Lean on purpose: none of the desktop (modules/base.nix, home-manager, Hyprland).
# Shares the ZFS impermanence (modules/zfs-impermanence.nix) and SSH (modules/ssh.nix)
# setup with the laptops. Installed with nixos-anywhere, see ./README.md.
{ lib, pkgs, ... }:

{
  imports = [
    ./disko.nix
    ../../modules/zfs-impermanence.nix
    ./monero.nix # Silk archive node, see the file.
    ./bitcoind.nix # Bitcoin full node for the on-chain swap stats, see the file.
    ./basicswap.nix # BasicSwap client for mammon's taker legs, see the file.
  ];

  # Hardware (drivers, CPU microcode, firmware) from the nixos-facter scan taken in the
  # installer, instead of a hand-kept hardware-configuration.nix.
  hardware.facter.reportPath = lib.mkIf (builtins.pathExists ./facter.json) ./facter.json;

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.supportedFilesystems.zfs = true;
  boot.tmp.cleanOnBoot = true;

  my.zfs.pool = "rpool";
  fileSystems."/persist".neededForBoot = true;

  networking.hostName = "nuc";
  networking.hostId = "cccb429e"; # Required by ZFS.

  # Weekly: this config from GitHub with the newest nixpkgs, installed for the next boot
  # (modules/auto-update.nix).
  autoUpdate.enable = true;

  # Firewall on (unlike the laptops): this box sits on the LAN. Tailscale is trusted,
  # and SSH is also open on the LAN (see below).
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    allowedTCPPorts = [ 22 ];
  };

  # SSH from the LAN as well as Tailscale (modules/ssh.nix allows only Tailscale): the
  # only way in until `sudo tailscale up`, and the fallback if Tailscale logs out
  # again. Keys only, as everywhere.
  services.openssh.settings.AllowUsers = lib.mkForce [
    "andrew@100.64.0.0/10"
    "andrew@fd7a:115c:a1e0::/48"
    "andrew@192.168.1.0/24"
  ];

  services.tailscale.enable = true;

  # IPv6 router advertisements go to the kernel here, not to dhcpcd (which keeps IPv4).
  # The router announces MTU 1280, while the line carries 1492 (PPPoE; measured from this
  # box, 2026-12-10). dhcpcd puts the announced MTU on its IPv6 routes and has no option
  # to ignore it; the kernel has one (accept_ra_mtu). At 1280, Tailscale's packets over
  # IPv6 (1360 bytes) don't fit: about one in five TCP segments this box sent through
  # Tailscale was dropped, which held node.silkmoney.net to 24 kB/s per connection
  # (2026-12-09). Not needed any more once the router announces the real MTU.
  # accept_ra and autoconf are the kernel's defaults; they are set because dhcpcd
  # switches them off while it handles the advertisements, so a `switch` without a
  # reboot also works (IPv6 then comes back with the router's next advertisement).
  networking.dhcpcd.IPv6rs = false;
  boot.kernel.sysctl = {
    "net.ipv6.conf.enp86s0.accept_ra" = 1;
    "net.ipv6.conf.enp86s0.autoconf" = 1;
    "net.ipv6.conf.enp86s0.accept_ra_mtu" = 0;
  };

  # No passwords at all: root is locked, andrew logs in with the SSH key only and
  # sudo doesn't ask (as on nixvps). The console offers no login.
  users.mutableUsers = false;
  users.users.root.hashedPassword = "!";
  users.users.andrew = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    hashedPassword = "!";
  };
  security.sudo.wheelNeedsPassword = false;

  # Same as the laptops (modules/base.nix): zram swap, earlyoom before the kernel OOM killer.
  zramSwap.enable = true;
  services.earlyoom.enable = true;

  # Nyx fuzzing (QEMU-Nyx on stock KVM): the fuzzed guest talks to the host through
  # the VMware I/O port, which KVM then allows from guest user space too. It exposes
  # no more of the host: a guest's own kernel could always reach that port.
  boot.extraModprobeConfig = ''
    options kvm enable_vmware_backdoor=y
  '';

  # ZFS's cache takes up to half the RAM by default and gives it back slowly, so builds
  # and fuzzing VMs ran short of memory (earlyoom). 8 GiB is plenty for this box.
  boot.kernelParams = [ "zfs.zfs_arc_max=${toString (8 * 1024 * 1024 * 1024)}" ];

  time.timeZone = "Europe/Warsaw";

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.settings.trusted-users = [ "@wheel" ]; # Deploys from the laptops (nixos-rebuild --target-host).
  nix.channel.enable = false;

  environment.systemPackages = with pkgs; [ git vim htop ];

  # What survives the root rollback. SSH's host key is already on /persist (modules/ssh.nix);
  # it and /persist/etc/machine-id are seeded at install time (README.md).
  environment.persistence."/persist" = {
    hideMounts = true;
    directories = [
      "/var/log"
      "/var/lib/nixos" # uid/gid map.
      "/var/lib/tailscale" # Node key: no re-login after reboot.
      "/var/lib/systemd" # Timers' last run, random seed.
    ];
    files = [ "/etc/machine-id" ];
    users.andrew.directories = [
      { directory = ".ssh"; mode = "0700"; }
    ];
  };

  system.stateVersion = "26.11";
}
