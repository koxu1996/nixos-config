#!/usr/bin/env bash
# screenshot.sh: captures for the bar's Tools menu (ToolsService.qml) and the Print keys.
#   region  pick an area, or click a window on this workspace
#   screen  the focused monitor
#   window  the active window
# Every capture goes to /tmp/shot-YYYYmmdd-HHMMSS.png and onto the clipboard (so into the
# clipboard history too); the notification offers Open and Copy path.
# Hyprland reports logical (layout) coordinates, which is also what grim -g takes, so the
# 2x internal display needs no scaling here.
set -euo pipefail

fail() {
    notify-send -a Screenshot -u critical "Screenshot failed" "$1" || true
    exit 1
}

# Save, copy, notify. $1 = file, $2 = what was captured ("1280×800 · region").
finish() {
    wl-copy --type image/png < "$1"
    # notify-send prints the chosen action (nothing if dismissed).
    choice=$(notify-send -a Screenshot -i "$1" -A open=Open -A copy="Copy path" \
        "Copied to clipboard" "$2 · $1" || true)
    case $choice in
    # Own scope: the viewer must not live in (and die with) the bar's cgroup.
    open) systemd-run --user --scope --quiet --collect -- xdg-open "$1" >/dev/null 2>&1 & ;;
    copy) printf %s "$1" | wl-copy ;;
    esac
}

out="/tmp/shot-$(date +%Y%m%d-%H%M%S).png"

case ${1:-} in
region)
    ws=$(hyprctl -j activeworkspace | jq -r '.id')
    # Visible windows on this workspace as slurp boxes ("x,y wxh"), clickable as targets.
    boxes=$(hyprctl -j clients | jq -r --argjson ws "$ws" \
        '.[] | select(.workspace.id == $ws and .mapped and (.hidden | not))
             | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')
    # Escape in slurp: exit quietly.
    geom=$(if [ -n "$boxes" ]; then printf '%s\n' "$boxes"; fi | slurp -d -b '#07080b9e' -c '#c5f36aff' -s '#00000000' -w 1 \
        -F 'JetBrains Mono') || exit 0
    [ -n "$geom" ] || exit 0
    grim -g "$geom" "$out" || fail "grim could not capture $geom"
    size=${geom#* }
    finish "$out" "${size%x*}×${size#*x} · region"
    ;;
screen)
    mon=$(hyprctl -j monitors | jq -r '.[] | select(.focused) | .name')
    [ -n "$mon" ] || fail "No focused monitor"
    grim -o "$mon" "$out" || fail "grim could not capture $mon"
    finish "$out" "$mon · full screen"
    ;;
window)
    geom=$(hyprctl -j activewindow | jq -r 'if .at then "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])" else empty end')
    [ -n "$geom" ] || fail "No active window"
    grim -g "$geom" "$out" || fail "grim could not capture $geom"
    size=${geom#* }
    finish "$out" "${size%x*}×${size#*x} · window"
    ;;
*)
    echo "usage: screenshot.sh region|screen|window" >&2
    exit 2
    ;;
esac
