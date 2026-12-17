// Bluetooth popup panel — TUI/terminal aesthetic (same family as VolumePanel):
// corner-tick frame with inline lowercase title, text toggles, radio device
// list with ▸ gutter, forget marker.
//   quickshell ipc -p ~/.config/quickshell-controlcenter call bluetooth toggle

import QtQuick 6.8
import QtQuick.Layouts 6.8
import QtQuick.Controls 6.8
import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Io
import "../../services" as QsServices
import "../../components/effects"

PanelWindow {
    id: root

    readonly property var pywal: QsServices.Pywal
    readonly property var bluetooth: QsServices.Bluetooth
    readonly property var adapter: Bluetooth.defaultAdapter

    // Connected first, then paired, then by name.
    readonly property var devices: [...Bluetooth.devices.values].sort((a, b) => {
        if (a.connected !== b.connected) return b.connected - a.connected
        if (a.bonded !== b.bonded) return b.bonded - a.bonded
        return (a.name ?? "").localeCompare(b.name ?? "")
    })

    readonly property color cSurface: pywal.surface
    readonly property color cPrimary: pywal.primary
    readonly property color cOnSurface: pywal.foreground
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted
    readonly property color cDestructive: pywal.scDestructive

    readonly property string mono: "JetBrainsMono Nerd Font"

    property bool shouldShow: false

    readonly property string targetScreenName: QsServices.Hypr.focusedMonitorName
    screen: Quickshell.screens.find(s => s.name === targetScreenName)
        ?? Quickshell.screens[0]

    anchors { top: true; right: true }
    margins { right: 12; top: 54 }

    implicitWidth: 340
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    visible: shouldShow || panel.opacity > 0

    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: shouldShow ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Process {
        id: settingsProcess
        command: ["blueman-manager"]
        onStarted: root.shouldShow = false
    }

    function toggle(): void { root.shouldShow = !root.shouldShow }

    function stateText(d) {
        if (d.state === BluetoothDeviceState.Connecting) return "connecting.."
        if (d.connected) return "connected"
        if (d.state === BluetoothDeviceState.Disconnecting) return "disconnecting.."
        if (d.bonded) return "paired"
        return "available"
    }

    component Corner: Item {
        property bool isTop: true
        property bool isLeft: true
        implicitWidth: 12
        implicitHeight: 12

        Rectangle {
            width: 12; height: 2
            y: parent.isTop ? 0 : parent.height - 2
            color: root.cPrimary
        }
        Rectangle {
            width: 2; height: 12
            x: parent.isLeft ? 0 : parent.width - 2
            color: root.cPrimary
        }
    }

    FocusScope {
        id: panelContent
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.shouldShow = false

        HoverHandler {
            id: hoverHandler
            onHoveredChanged: {
                if (hovered) closeTimer.stop()
                else if (root.shouldShow) closeTimer.restart()
            }
        }

        Timer {
            id: closeTimer
            interval: 400
            onTriggered: if (!hoverHandler.hovered) root.shouldShow = false
        }

        MouseArea { anchors.fill: parent; z: -1; onClicked: root.shouldShow = false }

        Rectangle {
            id: panel
            anchors.fill: parent
            radius: 0
            color: root.cSurface
            opacity: root.shouldShow ? 1.0 : 0.0
            scale: root.shouldShow ? 1.0 : 0.92
            transformOrigin: Item.TopRight

            Behavior on opacity { NumberAnimation { duration: 180; easing.bezierCurve: Material3Anim.standard } }
            Behavior on scale { NumberAnimation { duration: 260; easing.bezierCurve: Material3Anim.springBounce } }

            MouseArea { anchors.fill: parent; onClicked: (mouse) => mouse.accepted = true }

            ColumnLayout {
                id: content
                width: parent.width - 32
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 16
                spacing: 10

                // ---- top frame: ⌐ bluetooth ─── ¬ ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Corner { isTop: true; isLeft: true }

                    Text {
                        text: "bluetooth"
                        font.family: root.mono
                        font.pixelSize: 12
                        font.letterSpacing: 1
                        color: root.cPrimary
                    }

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 2; color: root.cPrimary }

                    Corner { isTop: true; isLeft: false }
                }

                // ---- status line + [on]/[off] ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.leftMargin: 12
                        Layout.fillWidth: true
                        text: {
                            if (root.bluetooth.softBlocked) return "blocked by rfkill"
                            const c = root.devices.filter(d => d.connected)
                            if (c.length > 0) return c[0].name ?? c[0].alias ?? "device"
                            return root.adapter?.enabled ? "no device connected" : "off"
                        }
                        font.family: root.mono
                        font.pixelSize: 12
                        color: root.cOnSurfaceVariant
                        elide: Text.ElideRight
                    }

                    // square toggle: accent when on, muted when off
                    Rectangle {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 20
                        color: root.adapter?.enabled
                            ? root.cPrimary
                            : Qt.rgba(root.cOnSurfaceVariant.r, root.cOnSurfaceVariant.g, root.cOnSurfaceVariant.b, 0.25)

                        Rectangle {
                            width: 14; height: 14
                            anchors.verticalCenter: parent.verticalCenter
                            x: root.adapter?.enabled ? parent.width - width - 3 : 3
                            color: root.adapter?.enabled ? root.cSurface : root.cOnSurfaceVariant
                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.bluetooth.togglePower()
                        }
                    }
                }

                // ---- scan line ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.leftMargin: 12
                        text: root.adapter?.discovering ? "[scanning..]" : "[ scan ]"
                        font.family: root.mono
                        font.pixelSize: 12
                        color: root.adapter?.discovering ? root.cPrimary : root.cOnSurface
                        opacity: (root.adapter?.enabled ?? false) ? 1 : 0.45

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.adapter) root.adapter.discovering = !root.adapter.discovering
                        }
                    }
                }

                // ---- device list ----
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.devices.length > 0
                        ? Math.min(deviceList.contentHeight, 280)
                        : 60
                    clip: true

                    ListView {
                        id: deviceList
                        anchors.fill: parent
                        spacing: 0
                        model: root.devices
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ScrollBar.vertical: ScrollBar {
                            policy: parent.contentHeight > parent.height
                                ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        }

                        delegate: Rectangle {
                            id: deviceItem
                            required property var modelData
                            readonly property bool isConnected: modelData.connected

                            width: deviceList.width
                            height: 26
                            color: itemArea.containsMouse
                                ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.06)
                                : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 30
                                anchors.rightMargin: 8
                                spacing: 0

                                Text {
                                    Layout.preferredWidth: 18
                                    text: deviceItem.isConnected ? "▸" : ""
                                    font.family: root.mono
                                    font.pixelSize: 12
                                    color: root.cPrimary
                                }

                                Text {
                                    text: deviceItem.isConnected ? "(•) " : "( ) "
                                    font.family: root.mono
                                    font.pixelSize: 12
                                    color: deviceItem.isConnected ? root.cPrimary : root.cOnSurfaceVariant
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: deviceItem.modelData.name ?? deviceItem.modelData.address ?? "unknown"
                                    font.family: root.mono
                                    font.pixelSize: 12
                                    font.weight: deviceItem.isConnected ? Font.Bold : Font.Normal
                                    color: deviceItem.isConnected ? root.cPrimary : root.cOnSurface
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: root.stateText(deviceItem.modelData)
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    color: deviceItem.isConnected ? root.cPrimary : root.cOnSurfaceVariant
                                    opacity: 0.8
                                }

                                // forget marker for paired devices
                                Text {
                                    visible: deviceItem.modelData.bonded
                                    Layout.preferredWidth: 26
                                    horizontalAlignment: Text.AlignRight
                                    text: "[x]"
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    color: forgetArea.containsMouse ? root.cDestructive : root.cOnSurfaceVariant
                                    opacity: forgetArea.containsMouse ? 1.0 : 0.6

                                    MouseArea {
                                        id: forgetArea
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        z: 10
                                        onClicked: deviceItem.modelData.forget()
                                    }
                                }
                            }

                            MouseArea {
                                id: itemArea
                                anchors.fill: parent
                                hoverEnabled: true
                                z: -1
                                onClicked: {
                                    const d = deviceItem.modelData
                                    if (d.connected) d.disconnect()
                                    else d.connect()
                                }
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: root.devices.length === 0
                        text: root.adapter?.enabled ? "no devices found" : "bluetooth disabled"
                        font.family: root.mono
                        font.pixelSize: 12
                        color: root.cOnSurfaceVariant
                    }
                }

                // ---- footer ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.leftMargin: 12
                        Layout.fillWidth: true
                        text: "settings"
                        font.family: root.mono
                        font.pixelSize: 12
                        color: openArea.containsMouse ? root.cOnSurface : root.cOnSurfaceVariant

                        MouseArea {
                            id: openArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsProcess.running = true
                        }
                    }
                }

                // ---- bottom frame ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Corner { isTop: false; isLeft: true }

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 2; color: root.cPrimary }

                    Corner { isTop: false; isLeft: false }
                }
            }
        }
    }
}