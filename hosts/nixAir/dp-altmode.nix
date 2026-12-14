# External displays over USB-C (DisplayPort alt mode): AsahiLinux/linux's experimental
# "fairydust" bits for the MacBook Air M2, on top of the kernel in ./touchid. The drivers
# (DCP/DCPEXT, DPTX, the display crossbar, the ATC PHY) are already in that kernel; missing were
# the CD321x hotplug signal and the device tree that enables DCPEXT and routes it to a USB-C port:
#   0001, 0002  usb: typec: tipd: HPD tracking + DRM out-of-band hotplug (fairydust 4ab9efad9527,
#               8b558ccc5a3f), verbatim.
#   0003        t8112-j413 device tree: fairydust's dp-altmode dts hacks (5229592c114e,
#               1aef7d5e371f) rebased onto this tree, without their USB4 nodes.
# One port only (atcphy1, fairydust's "blessed" one); hot/cold plug has quirks upstream.
# boot.kernelPatches reaches the kernel through ./touchid/linux-asahi-sep.nix's _kernelPatches,
# and m1n1's boot.bin is rebuilt from this kernel's dtbs, so the device tree follows.
{
  boot.kernelPatches = [
    {
      name = "tipd-cd321x-data-status";
      patch = ./dp-altmode/0001-usb-typec-tipd-Track-data_status-changes-for-CD321x.patch;
    }
    {
      name = "tipd-drm-oob-hotplug";
      patch = ./dp-altmode/0002-usb-typec-tipd-HACK-Use-drm-oob-hotplug-event.patch;
    }
    {
      name = "t8112-j413-dp-altmode-dts";
      patch = ./dp-altmode/0003-arm64-dts-apple-t8112-j413-DP-alt-mode.patch;
    }
  ];
}
