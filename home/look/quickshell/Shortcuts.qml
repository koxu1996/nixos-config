// Shortcuts.qml: the keyboard shortcut cheat sheet, on the overlay layer of the focused screen.
// Sections, each in groups of cards, filtered as you type:
//   - Hyprland: the live binds (`hyprctl binds -j`, read on every open), by their descriptions
//     "group<TAB>keys<TAB>text" (help() in home/hyprland.nix). Other descriptions ("hud:x Text",
//     clutch's) and binds without one show up too, under their prefix / "Undocumented", so a
//     new bind is never missing from the sheet.
//   - kitty: ~/.config/shortcuts/kitty.json, generated from the same list as kitty.conf
//     (home/look/terminal.nix).
//   - Neovim: ~/.config/shortcuts/nvim.json (home/nvim.nix); the bar: shortcuts-bar.json here.
// Toggle: `quickshell ipc -c bar call shortcuts toggle` (mainMod + / in hyprland.nix: Alt, Cmd on the MacBook). Esc or a
// click outside closes. No animations besides the fade; the body is loaded only while open.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: sheet

    property bool shown: false
    property string query: ""
    property var hyprland: []   // [{group, keys, text}]
    property var kitty: null    // {title, entries}
    property var nvim: null
    property var bar: null

    // [{title, groups: [{name, entries: [{keys, text}]}]}], filtered by the query.
    readonly property var sections: {
        const words = query.trim().toLowerCase().split(/\s+/).filter(w => w !== "");
        const out = [];
        const add = (title, entries) => {
            const groups = [];
            const seen = new Set();
            for (const e of entries ?? []) {
                const id = `${e.group}\t${e.keys}\t${e.text}`;
                if (seen.has(id)) continue; // workspaces 1…10, tabs 2…9: one line each
                seen.add(id);
                const hay = `${title} ${e.group} ${e.keys} ${e.text}`.toLowerCase();
                if (!words.every(w => hay.includes(w))) continue;
                let g = groups.find(x => x.name === e.group);
                if (!g) { g = { name: e.group, entries: [] }; groups.push(g); }
                g.entries.push({ keys: e.keys, text: e.text });
            }
            if (groups.length > 0) out.push({ title, groups });
        };
        add("Hyprland", hyprland);
        add(kitty?.title ?? "kitty", kitty?.entries);
        add(nvim?.title ?? "Neovim", nvim?.entries);
        add(bar?.title ?? "Bar", bar?.entries);
        return out;
    }

    function open() {
        const monitor = Hyprland.focusedMonitor?.name;
        screen = Quickshell.screens.find(s => s.name === monitor) ?? Quickshell.screens[0];
        query = "";
        binds.running = true;
        kittyFile.reload();
        nvimFile.reload();
        barFile.reload();
        visible = true;
        shown = true;
    }

    function close() {
        if (!shown) return;
        shown = false;
        hideAfterFade.restart();
    }

    function toggle() { shown ? close() : open(); }

    IpcHandler {
        target: "shortcuts"
        function toggle(): void { sheet.toggle(); }
    }

    Timer { id: hideAfterFade; interval: Theme.durationFast; onTriggered: if (!sheet.shown) sheet.visible = false }

    // ---- Data -----------------------------------------------------------------------
    // Modifier bits of hyprctl's modmask. Alt is the main modifier (Cmd on the MacBook).
    function modLabel(mask) {
        const parts = [];
        if (mask & 64) parts.push("Super");
        if (mask & 4) parts.push("Ctrl");
        if (mask & 8) parts.push("Alt");
        if (mask & 1) parts.push("Shift");
        return parts.join(" ");
    }

    function parseBinds(list) {
        const out = [];
        for (const b of list) {
            const d = b.description ?? "";
            const fields = d.split("\t");
            if (fields.length === 3) {
                out.push({ group: fields[0], keys: fields[1], text: fields[2] });
                continue;
            }
            // Helper binds (the drop-down's Shift + ` tracking) aren't shortcuts of their own.
            if (b.non_consuming || b.release) continue;
            const keys = [modLabel(b.modmask), b.key || (b.keycode ? `code:${b.keycode}` : "?")]
                .filter(s => s !== "").join(" ");
            const m = d.match(/^(\w+):\S*\s+(.*)$/); // clutch: "hud:capture Capture screen"
            if (m) out.push({ group: m[1] === "hud" ? "Clutch HUD" : m[1], keys, text: m[2] });
            else if (d !== "") out.push({ group: "Other", keys, text: d });
            else out.push({ group: "Undocumented", keys, text: `${b.dispatcher} ${b.arg}`.trim() });
        }
        return out;
    }

    Process {
        id: binds
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { sheet.hyprland = sheet.parseBinds(JSON.parse(text)); } catch (e) { sheet.hyprland = []; }
            }
        }
    }

    function readJson(file) {
        try { return JSON.parse(file.text()); } catch (e) { return null; }
    }
    FileView {
        id: kittyFile
        path: Quickshell.env("HOME") + "/.config/shortcuts/kitty.json"
        onLoaded: sheet.kitty = sheet.readJson(kittyFile)
    }
    FileView {
        id: nvimFile
        path: Quickshell.env("HOME") + "/.config/shortcuts/nvim.json"
        onLoaded: sheet.nvim = sheet.readJson(nvimFile)
    }
    FileView {
        id: barFile
        path: Quickshell.shellDir + "/shortcuts-bar.json"
        onLoaded: sheet.bar = sheet.readJson(barFile)
    }

    // ---- Window ---------------------------------------------------------------------
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-shortcuts"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"
    visible: false

    Item {
        anchors.fill: parent
        opacity: sheet.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: sheet.shown ? Theme.durationNormal : Theme.durationFast
                easing.type: Easing.OutCubic
            }
        }

        // Scrim: click to close.
        Rectangle {
            anchors.fill: parent
            color: Theme.shadow
            MouseArea { anchors.fill: parent; onClicked: sheet.close() }
        }

        RectangularShadow {
            anchors.fill: panel
            radius: panel.radius
            offset: Qt.vector2d(0, 10)
            blur: 40
            spread: 0
            color: Theme.shadow
        }

        Rectangle {
            id: panel

            anchors.centerIn: parent
            width: Math.min(parent.width - 80, 1180)
            height: Math.min(parent.height - 80, 820)
            radius: Theme.radiusLarge
            color: Theme.raised
            border.width: Theme.borderWidth
            border.color: Theme.border

            // Clicks inside the panel must not reach the scrim.
            MouseArea { anchors.fill: parent }

            Loader {
                anchors.fill: parent
                anchors.margins: Theme.popupPadding
                active: sheet.visible
                sourceComponent: body
            }
        }
    }

    Component {
        id: body

        ColumnLayout {
            spacing: Theme.popupSpacing

            // ---- Header: title + filter ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: "Shortcuts"
                    color: Theme.textPrimary
                    font.family: Theme.sansFont
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: Theme.radiusSmall
                    color: Theme.inset
                    border.width: Theme.borderWidth
                    border.color: filter.activeFocus ? Theme.accent : Theme.borderSubtle

                    TextInput {
                        id: filter
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        selectionColor: Theme.accentBg
                        font.family: Theme.sansFont
                        font.pixelSize: Theme.fontSize
                        focus: true
                        Component.onCompleted: forceActiveFocus()
                        onTextChanged: sheet.query = text
                        Keys.onEscapePressed: sheet.close()

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: filter.text === ""
                            text: "Filter: a key, an action or an app"
                            color: Theme.textDisabled
                            font: filter.font
                        }
                    }
                }

                Text {
                    text: "Esc closes"
                    color: Theme.textSecondary
                    font.family: Theme.sansFont
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            // ---- Sections ----
            Flickable {
                id: scroller
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: content.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: content
                    width: scroller.width
                    spacing: 18

                    Text {
                        visible: sheet.sections.length === 0
                        text: "Nothing matches."
                        color: Theme.textSecondary
                        font.family: Theme.sansFont
                        font.pixelSize: Theme.fontSize
                    }

                    Repeater {
                        model: sheet.sections

                        Column {
                            required property var modelData
                            width: content.width
                            spacing: 8

                            Text {
                                text: modelData.title.toUpperCase()
                                color: Theme.accent
                                font.family: Theme.sansFont
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.DemiBold
                                font.letterSpacing: 1
                            }

                            Flow {
                                width: parent.width
                                spacing: 10

                                Repeater {
                                    model: modelData.groups

                                    Rectangle {
                                        id: card
                                        required property var modelData
                                        width: Math.floor((content.width - 20) / 3)
                                        height: cardColumn.implicitHeight + 20
                                        radius: Theme.radius
                                        color: Theme.inset
                                        border.width: Theme.borderWidth
                                        border.color: Theme.borderSubtle

                                        Column {
                                            id: cardColumn
                                            x: 10
                                            y: 10
                                            width: card.width - 20
                                            spacing: 6

                                            Text {
                                                text: card.modelData.name
                                                color: Theme.textPrimary
                                                font.family: Theme.sansFont
                                                font.pixelSize: Theme.fontSize
                                                font.weight: Font.DemiBold
                                            }

                                            Repeater {
                                                model: card.modelData.entries

                                                RowLayout {
                                                    required property var modelData
                                                    width: cardColumn.width
                                                    spacing: 8

                                                    Rectangle {
                                                        Layout.alignment: Qt.AlignTop
                                                        implicitWidth: keyText.implicitWidth + 12
                                                        implicitHeight: keyText.implicitHeight + 6
                                                        radius: Theme.radiusSmall
                                                        color: Theme.accentBg

                                                        Text {
                                                            id: keyText
                                                            anchors.centerIn: parent
                                                            text: modelData.keys
                                                            color: Theme.accent
                                                            font.family: Theme.monoFont
                                                            font.pixelSize: Theme.fontSizeSmall
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.text
                                                        color: Theme.textSecondary
                                                        font.family: Theme.sansFont
                                                        font.pixelSize: Theme.fontSize
                                                        wrapMode: Text.Wrap
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
