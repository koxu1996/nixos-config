// ClipboardChip.qml: clipboard icon in the bar; click opens the clipboard history (newest
// first, filter as you type). Picking a clip types it into the focused window and leaves
// the clipboard alone. Copied images (region screenshots) sit in a strip of thumbnails above;
// clicking one pastes it (through the clipboard: an image can't be typed). Data: ClipboardService.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Item {
    id: root

    implicitWidth: chip.implicitWidth
    implicitHeight: chip.implicitHeight

    Rectangle {
        id: chip

        implicitWidth: Theme.barIconSize + Theme.barChipPadding * 2
        implicitHeight: Theme.barChipHeight
        radius: Theme.radiusSmall
        color: (chipMouse.containsMouse || PopupManager.hovers(chipMouse)) || popup.open ? Theme.chipHover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.durationFast } }

        AppGlyph {
            anchors.centerIn: parent
            kind: "clipboard"
            size: Theme.barIconSize
            color: Theme.barIcon
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: popup.toggle()
        }
    }

    BarPopup {
        id: popup
        anchorItem: chip
        align: "right"

        readonly property int shadowPad: 18
        property string filter: ""
        property int selected: 0
        readonly property var shown: {
            const f = filter.trim().toLowerCase();
            return f === "" ? ClipboardService.entries
                            : ClipboardService.entries.filter(e => e.preview.toLowerCase().includes(f));
        }
        onShownChanged: selected = 0

        function toggle() { if (open) close(); else if (!PopupManager.justClosed("clipboard")) show(); }

        function show() {
            ClipboardService.refresh();
            filter = "";
            selected = 0;
            PopupManager.opened("clipboard");
            visible = true;
            fadeInDelay.restart();
        }

        function close() {
            fadeInDelay.stop();
            open = false;
            PopupManager.closed("clipboard");
            hideAfterFade.restart();
        }

        function pick(i) {
            const e = shown[i];
            if (!e) return;
            close();
            ClipboardService.type(e);
        }

        Connections {
            target: PopupManager
            function onCurrentChanged() { if (popup.visible && PopupManager.current !== "clipboard") popup.close(); }
        }

        cardWidth: card.width + shadowPad
        cardHeight: card.height + shadowPad

        Timer { id: fadeInDelay; interval: 16; onTriggered: { popup.open = true; body.item?.focusField(); } }
        Timer { id: hideAfterFade; interval: Theme.durationNormal; onTriggered: if (!popup.open) popup.visible = false }

        RectangularShadow {
            anchors.fill: card
            opacity: card.opacity
            scale: card.scale
            transformOrigin: Item.TopRight
            radius: card.radius
            offset: Qt.vector2d(0, 4)
            blur: 14
            color: Theme.shadow
        }

        Rectangle {
            id: card

            x: popup.shadowPad
            width: 360
            height: body.implicitHeight + Theme.popupPadding * 2
            radius: Theme.radiusLarge
            color: Theme.raised
            border.width: Theme.borderWidth
            border.color: Theme.border

            transformOrigin: Item.TopRight
            opacity: popup.open ? 1 : 0
            scale: popup.open ? 1 : 0.94
            Behavior on opacity { NumberAnimation { duration: Theme.durationNormal; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: Theme.durationNormal; easing.type: Easing.OutCubic } }

            // The body only while open: nothing in a closed popup.
            Loader {
                id: body
                x: Theme.popupPadding
                y: Theme.popupPadding
                width: parent.width - Theme.popupPadding * 2
                active: popup.visible
                sourceComponent: ColumnLayout {
                    function focusField() { field.forceActiveFocus(); }

                    spacing: 10

                    // Header: title, count, clear.
                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "CLIPBOARD"
                            color: Theme.textSecondary
                            font.family: Theme.monoFont
                            font.pixelSize: Theme.fontSizeSmall
                            font.letterSpacing: 0.6
                        }
                        Text {
                            text: popup.filter.trim() === "" ? `${ClipboardService.entries.length}`
                                  : `${popup.shown.length} of ${ClipboardService.entries.length}`
                            color: Theme.textDisabled
                            font.family: Theme.monoFont
                            font.pixelSize: Theme.fontSizeSmall
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            visible: ClipboardService.entries.length > 0 || ClipboardService.images.length > 0
                            text: "Clear"
                            color: clearMouse.containsMouse ? Theme.error : Theme.textSecondary
                            font.family: Theme.sansFont
                            font.pixelSize: Theme.fontSizeSmall
                            MouseArea {
                                id: clearMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ClipboardService.clear()
                            }
                        }
                    }

                    // Filter field.
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: Theme.radiusSmall
                        color: Theme.inset
                        border.width: Theme.borderWidth
                        border.color: field.activeFocus ? Theme.alpha(Theme.accent, 0.5) : Theme.borderSubtle

                        TextInput {
                            id: field
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            selectionColor: Theme.alpha(Theme.accent, 0.35)
                            font.family: Theme.sansFont
                            font.pixelSize: Theme.fontSize
                            clip: true
                            onTextChanged: popup.filter = text
                            Component.onCompleted: forceActiveFocus()

                            Keys.onPressed: event => {
                                const n = popup.shown.length;
                                if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab)
                                    popup.selected = Math.min(n - 1, popup.selected + 1);
                                else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)
                                    popup.selected = Math.max(0, popup.selected - 1);
                                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                    popup.pick(popup.selected);
                                else if (event.key === Qt.Key_Escape)
                                    popup.close();
                                else
                                    return;
                                event.accepted = true;
                                list.positionViewAtIndex(popup.selected, ListView.Contain);
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: field.text === ""
                                text: "Filter"
                                color: Theme.textDisabled
                                font: field.font
                            }
                        }
                    }

                    // Images, newest first: a row of thumbnails (only while not filtering).
                    ListView {
                        id: imageStrip
                        Layout.fillWidth: true
                        Layout.preferredHeight: 64
                        visible: popup.filter.trim() === "" && ClipboardService.images.length > 0
                        orientation: ListView.Horizontal
                        spacing: 6
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: ClipboardService.images

                        delegate: Rectangle {
                            id: thumb
                            required property var modelData

                            width: 96
                            height: 64
                            radius: Theme.radiusSmall
                            color: Theme.inset
                            border.width: Theme.borderWidth
                            border.color: thumbMouse.containsMouse ? Theme.alpha(Theme.accent, 0.6) : Theme.borderSubtle

                            Image {
                                anchors.fill: parent
                                anchors.margins: 3
                                source: "file://" + thumb.modelData.file
                                sourceSize.width: 192 // decode small: screenshots are full-resolution
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                            }

                            MouseArea {
                                id: thumbMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { popup.close(); ClipboardService.pasteImage(thumb.modelData); }
                            }

                            // Remove this image.
                            Rectangle {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 4
                                width: 18
                                height: 18
                                radius: 9
                                visible: thumbMouse.containsMouse || removeImageMouse.containsMouse
                                color: removeImageMouse.containsMouse ? Theme.error : Theme.alpha(Theme.base, 0.85)

                                Text {
                                    anchors.centerIn: parent
                                    text: "×"
                                    color: Theme.textPrimary
                                    font.family: Theme.sansFont
                                    font.pixelSize: Theme.fontSize
                                }

                                MouseArea {
                                    id: removeImageMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ClipboardService.removeImage(thumb.modelData)
                                }
                            }
                        }
                    }

                    // Clips, newest first.
                    ListView {
                        id: list
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(contentHeight, 40 * 9)
                        visible: popup.shown.length > 0
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: popup.shown

                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool current: popup.selected === index

                            width: list.width
                            height: 40
                            radius: Theme.radiusSmall
                            color: current ? Theme.accentBg : rowMouse.containsMouse ? Theme.raisedHigh : "transparent"

                            Text {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 20 - (rowMouse.containsMouse ? 24 : 0)
                                text: row.modelData.preview
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                textFormat: Text.PlainText
                                color: row.current ? Theme.accent : Theme.textPrimary
                                font.family: Theme.monoFont
                                font.pixelSize: Theme.fontSize
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: popup.pick(row.index)
                            }

                            // Remove this clip from the history.
                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                visible: rowMouse.containsMouse || removeMouse.containsMouse
                                text: "×"
                                color: removeMouse.containsMouse ? Theme.error : Theme.textDisabled
                                font.family: Theme.sansFont
                                font.pixelSize: Theme.fontSizeLarge

                                MouseArea {
                                    id: removeMouse
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ClipboardService.remove(row.modelData)
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: popup.shown.length === 0 && !imageStrip.visible
                        horizontalAlignment: Text.AlignHCenter
                        topPadding: 12
                        bottomPadding: 12
                        text: ClipboardService.entries.length === 0 ? "Nothing copied since boot" : "No clip matches"
                        color: Theme.textDisabled
                        font.family: Theme.sansFont
                        font.pixelSize: Theme.fontSize
                    }

                    // Hints.
                    Text {
                        text: `<font color="${Theme.textSecondary}">↑↓</font> select&nbsp;&nbsp;&nbsp;&nbsp;<font color="${Theme.textSecondary}">↵</font> type&nbsp;&nbsp;&nbsp;&nbsp;<font color="${Theme.textSecondary}">esc</font> close`
                        textFormat: Text.StyledText
                        color: Theme.textDisabled
                        font.family: Theme.monoFont
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
        }
    }
}
