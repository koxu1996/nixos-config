# floki's disk: the 20 GB virtio disk, BIOS boot (no UEFI on this VPS): GPT with a 1 MiB BIOS
# boot partition for GRUB and one ext4 root. Destructive only when run by nixos-anywhere.
{ ... }:
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/vda";
    content = {
      type = "gpt";
      partitions = {
        boot = { size = "1M"; type = "EF02"; priority = 1; };
        root = {
          size = "100%";
          content = { type = "filesystem"; format = "ext4"; mountpoint = "/"; };
        };
      };
    };
  };
}
