# Hyprland patch: a tiled window dragged by a client's move request (Chrome's tab strip, a
# GTK header bar) or mainMod + drag is picked up where it is on screen, at its on-screen size.
#
# Upstream centres the window's tile on the cursor when it turns floating
# (DragController::updateDragWindow). Grabbed by its title bar, it jumps up by half its
# height and is then dragged by its middle; and the tile includes the gaps, so the window
# also grows by the gaps. The patch keeps its on-screen box, moved by however far the cursor
# went to pass the drag threshold, so the grabbed point stays under the cursor.
#
# Hyprland 0.56.2 (2026-11); drop this once upstream keeps the grab point.
{ ... }:
{
  nixpkgs.overlays = [
    (final: prev: {
      hyprland = prev.hyprland.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./hyprland-0.56.2-drag-keep-grab-point.patch ];
      });
    })
  ];
}
