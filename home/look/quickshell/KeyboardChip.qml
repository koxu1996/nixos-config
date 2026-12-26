// KeyboardChip.qml: the keyboard layout, "DV" (Polish programmer Dvorak) or "PL" (Polish
// programmer, QWERTY); a click switches every keyboard to the other one. The layouts are
// kb_layout/kb_variant in home/hyprland.nix, Dvorak first. Hyprland reports each switch as an
// "activelayout" event; the layout at start comes from `hyprctl devices`.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Item {
    id: root

    // The active keymap's name as Hyprland gives it, e.g. "Polish (programmer Dvorak)".
    property string keymap: ""
    readonly property bool dvorak: keymap === "" || keymap.indexOf("Dvorak") !== -1

    implicitWidth: chip.implicitWidth
    implicitHeight: chip.implicitHeight

    Process {
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards ?? [];
                    const kb = kbs.find(k => k.main) ?? kbs[0];
                    if (kb) root.keymap = kb.active_keymap;
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        // "activelayout>>apple-mtp-keyboard,Polish (programmer Dvorak)"; the name may hold commas.
        function onRawEvent(event) {
            if (event.name !== "activelayout") return;
            const comma = event.data.indexOf(",");
            if (comma !== -1) root.keymap = event.data.slice(comma + 1);
        }
    }

    Rectangle {
        id: chip

        implicitWidth: label.implicitWidth + Theme.barChipPadding * 2
        implicitHeight: Theme.barChipHeight
        radius: Theme.radiusSmall
        color: chipMouse.containsMouse ? Theme.chipHover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.durationFast } }

        Text {
            id: label
            anchors.centerIn: parent
            text: root.dvorak ? "DV" : "PL"
            color: root.dvorak ? Theme.textPrimary : Theme.warning
            font.family: Theme.sansFont
            font.pixelSize: Theme.fontSize
            font.weight: Font.Medium
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"])
        }
    }
}
