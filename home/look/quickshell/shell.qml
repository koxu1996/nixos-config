// Quickshell bar for Hyprland (the whole top bar; no waybar under Hyprland).
// Left: system menu (snowflake), workspace selector. Centre: kept free for the notch.
// Right end, in four groups: Touch ID (only while a fingerprint check waits) and now playing;
// CPU/memory stats, Syncthing, Tailscale, AI agent usage, clipboard history, tools; keyboard layout, speaker volume, Glow, Wi-Fi +
// battery (where the host has them, Host.qml); clock, notifications. Toasts: top-right below the bar. Right edge: the Claude dock (Herdr agents).
// One set per screen. Started by the quickshell user service (hyprland-session.target).
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

ShellRoot {
    // Notification popups (the notification daemon lives in NotificationService).
    Toasts {}

    // App launcher (Super+D): one window, opened on the focused screen.
    Launcher {}
    Shortcuts {} // the Alt+/ (Cmd+/) cheat sheet

    // Claude dock: Herdr's coding agents on the right screen edge (ClaudeAgents).
    Variants {
        model: Quickshell.screens
        ClaudeDock {
            required property var modelData
            screen: modelData
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property var modelData

            // The bar: full width, 32px, reserves its space (exclusive zone) so windows
            // start below it. Background: Theme.barSurface, blurred by Hyprland (the
            // "quickshell-bar" layer rule in home/hyprland.nix).
            // With the MacBook notch shown (kernel appledrm.show_notch=1, 1280×832 logical)
            // the bar lives beside the notch: nothing is placed in the centre gap.
            PanelWindow {
                id: bar

                // The notch adds 32 logical px of height (64 physical) above the usual 800.
                readonly property bool hasNotch: perScreen.modelData.name === "eDP-1"
                                                 && perScreen.modelData.height >= 832
                // Width kept free around the screen centre: the notch plus a small margin
                // (my.look.notchGap; 0 on hosts without a notch).
                readonly property int notchGap: hasNotch ? Host.notchGap : 0

                screen: perScreen.modelData
                anchors { top: true; left: true; right: true }
                implicitHeight: 32
                color: "transparent"
                WlrLayershell.namespace: "quickshell-bar"
                // Never takes keyboard focus: popups are their own overlay layers with their own
                // focus (BarPopup). When the bar took focus, Hyprland handed it back to the hidden
                // drop-down terminal on close, which popped that terminal up.
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                Item {
                    id: strip
                    anchors.fill: parent

                Rectangle {
                    anchors.fill: parent
                    color: Theme.barSurface

                    Rectangle {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: Theme.borderWidth
                        color: Theme.alpha(Theme.border, 0.6)
                    }
                }

                // ---- Left half: system menu, workspaces ----
                SystemChip {
                    id: systemChip
                    x: 6
                    anchors.verticalCenter: workspaces.verticalCenter
                }

                Workspaces {
                    id: workspaces
                    anchors.left: systemChip.right
                    anchors.leftMargin: 6
                }

                // Fullscreen (hyprland.nix lays fullscreen windows out below the bar): the whole
                // bar row turns black, so it blends with the notch, as on macOS. It also swallows
                // clicks, since the widgets underneath are hidden.
                // Counts the shown special workspace too (the drop-down terminal lives on one),
                // which Hyprland reports only through "activespecial" events.
                readonly property var monitor: Hyprland.monitorFor(perScreen.modelData)
                property string shownSpecial: ""
                readonly property bool fullscreenHere: (monitor?.activeWorkspace?.hasFullscreen ?? false)
                    || (shownSpecial !== ""
                        && (Hyprland.workspaces.values.find(w => w.name === shownSpecial)?.hasFullscreen ?? false))

                // Events only report changes: a bar started while a special workspace is shown
                // (a restart after a switch, with the drop-down open) reads the current one from
                // the monitor's IPC object instead.
                // (A refresh before Quickshell knows the monitor is lost, hence on monitor too.)
                Component.onCompleted: if (monitor) Hyprland.refreshMonitors()
                onMonitorChanged: if (monitor) Hyprland.refreshMonitors()
                Connections {
                    target: strip.monitor
                    function onLastIpcObjectChanged() {
                        const name = strip.monitor.lastIpcObject?.specialWorkspace?.name;
                        if (name !== undefined) strip.shownSpecial = name;
                    }
                }

                Connections {
                    target: Hyprland
                    // "activespecial>>special:dropterm,eDP-1" (empty name when it closes).
                    function onRawEvent(event) {
                        if (event.name !== "activespecial") return;
                        const [name, monitorName] = event.data.split(",");
                        if (monitorName === strip.monitor?.name) strip.shownSpecial = name;
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    z: 100
                    visible: strip.fullscreenHere
                    color: Theme.notchFill

                    MouseArea { anchors.fill: parent }
                }

                // ---- Right half ----
                Row {
                    id: rightEnd
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    // Four groups, a wider gap between them: what's happening (fingerprint,
                    // media), the machine and its services, the controls, time.
                    component GroupGap: Item { width: 10; height: 1 }

                    // Only while a fingerprint check waits for a finger (sudo, passkeys), or a
                    // passkey request waits for an answer (PasskeyPopup under it).
                    FingerprintChip {}
                    Media { compact: true } // cover + equaliser
                    GroupGap {}

                    SystemStats {}
                    Syncthing {}
                    TailscaleChip {}
                    // AI agent usage (home/agent-usage); loaded by URL, since the file and
                    // the qs.Ui module it needs only exist where programs.agent-usage is on.
                    Loader { active: Host.agentUsage; source: active ? "AgentsChip.qml" : "" }
                    ClipboardChip {}
                    ToolsChip {}
                    GroupGap {}

                    KeyboardChip {} // DV / PL layout; click switches
                    Volume {}
                    GlowButton {}
                    // Wi-Fi and battery only where the host has them (my.look.*).
                    Loader { active: Host.wifi; sourceComponent: Wifi {} }
                    Loader { active: Host.battery; sourceComponent: Battery {} }
                    GroupGap {}

                    ClockChip {}
                    NotificationChip {}
                }
                }
            }
        }
    }
}
