// WiFi popup panel — TUI/terminal aesthetic (same family as VolumePanel):
// corner-tick frame, inline lowercase title, text toggle, plain mono metrics,
// section headers, radio + ▸ device rows, inline passphrase prompt.
//   quickshell ipc -p ~/.config/quickshell-controlcenter call network toggle

import QtQuick 6.8
import QtQuick.Layouts 6.8
import QtQuick.Controls 6.8
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../../services" as QsServices
import "../../components/effects"

PanelWindow {
    id: root

    readonly property var pywal: QsServices.Pywal
    readonly property var network: QsServices.Network

    // Active network first, then signal strength desc.
    readonly property var sortedNetworks: [...network.networks].sort((a, b) => {
        if (a.active !== b.active) return b.active - a.active
        return b.strength - a.strength
    })

    readonly property var knownNetworks: sortedNetworks.filter(n => n.active || network.isNetworkSaved(n.ssid))
    readonly property var otherNetworks: sortedNetworks.filter(n => knownNetworks.indexOf(n) === -1)

    readonly property color cSurface: pywal.surface
    readonly property color cPrimary: pywal.primary
    readonly property color cOnSurface: pywal.foreground
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted
    readonly property color cDestructive: pywal.scDestructive

    readonly property string mono: "JetBrainsMono Nerd Font"

    property bool shouldShow: false
    // SSID of the row whose inline passphrase input is open (empty = none).
    property string openSSID: ""

    onShouldShowChanged: {
        if (shouldShow) network.startMetrics()
        else network.stopMetrics()
    }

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
        command: ["nm-connection-editor"]
        onStarted: root.shouldShow = false
    }

    function toggle(): void {
        root.shouldShow = !root.shouldShow
        if (root.shouldShow) root.network.rescanWifi()
    }

    function fmtRate(bytesPerSec: real): string {
        if (bytesPerSec < 1024) return Math.round(bytesPerSec) + " B/s"
        if (bytesPerSec < 1048576) return (bytesPerSec / 1024).toFixed(1) + " KB/s"
        return (bytesPerSec / 1048576).toFixed(1) + " MB/s"
    }

    function fmtTotal(bytes: real): string {
        if (bytes < 1024) return Math.round(bytes) + " B"
        if (bytes < 1048576) return (bytes / 1024).toFixed(1) + " KB"
        if (bytes < 1073741824) return (bytes / 1048576).toFixed(1) + " MB"
        return (bytes / 1073741824).toFixed(2) + " GB"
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

    // label + value metric cell
    component Metric: RowLayout {
        property string label
        property string value
        spacing: 6
        Text {
            text: parent.label
            font.family: root.mono
            font.pixelSize: 10
            color: root.cOnSurfaceVariant
            opacity: 0.85
        }
        Text {
            text: parent.value
            font.family: root.mono
            font.pixelSize: 11
            font.weight: Font.Bold
            color: root.cOnSurface
        }
    }

    // ---- network row: ▸ gutter, radio, ssid, %, [x] ----
    component NetRow: Rectangle {
        id: netItem
        required property var modelData
        readonly property bool isActive: modelData.active
        readonly property string ssid: modelData.ssid
        readonly property bool isSaved: root.network.isNetworkSaved(ssid)
        readonly property bool needsPass: !isActive && !isSaved && modelData.isSecure

        function activate(): void {
            if (isActive) return
            if (isSaved || !modelData.isSecure) {
                root.network.connectToNetwork(ssid, "")
            } else {
                passInput.text = ""
                root.openSSID = netItem.ssid
                rowHeight.targetHeight = 30 + 34
                Qt.callLater(passInput.forceActiveFocus)
            }
        }

        function confirmPass(): void {
            if (passInput.text.length === 0) return
            root.network.connectToNetwork(netItem.ssid, passInput.text)
            root.openSSID = ""
            rowHeight.targetHeight = 30
            passInput.text = ""
        }

        function cancelPass(): void {
            root.openSSID = ""
            rowHeight.targetHeight = 30
            passInput.text = ""
        }

        width: ListView.view.width
        height: rowHeight.targetHeight
        Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        color: itemArea.containsMouse
            ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.06)
            : "transparent"

        QtObject {
            id: rowHeight
            property int targetHeight: 30
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                Layout.leftMargin: 22
                Layout.rightMargin: 8
                spacing: 0

                Text {
                    Layout.preferredWidth: 18
                    text: netItem.isActive ? "▸" : ""
                    font.family: root.mono
                    font.pixelSize: 12
                    color: root.cPrimary
                }

                Text {
                    text: netItem.isActive ? "(•) " : "( ) "
                    font.family: root.mono
                    font.pixelSize: 12
                    color: netItem.isActive ? root.cPrimary : root.cOnSurfaceVariant
                }

                Text {
                    Layout.fillWidth: true
                    text: netItem.ssid + (netItem.modelData.isSecure ? " *" : "")
                    font.family: root.mono
                    font.pixelSize: 12
                    font.weight: netItem.isActive ? Font.Bold : Font.Normal
                    color: netItem.isActive ? root.cPrimary : root.cOnSurface
                    elide: Text.ElideRight
                }

                Text {
                    text: netItem.modelData.strength + "%"
                    font.family: root.mono
                    font.pixelSize: 10
                    color: root.cOnSurfaceVariant
                    opacity: 0.8
                }

                // forget marker for saved rows
                Text {
                    visible: netItem.isSaved && !netItem.isActive
                    Layout.preferredWidth: 28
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
                        onClicked: root.network.forgetNetwork(netItem.ssid)
                    }
                }
            }

            // Inline passphrase prompt: > [field] [ok] [x]
            RowLayout {
                visible: netItem.needsPass && root.openSSID === netItem.ssid
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                Layout.leftMargin: 40
                Layout.rightMargin: 8
                Layout.bottomMargin: 0
                spacing: 6

                Text {
                    text: ">"
                    font.family: root.mono
                    font.pixelSize: 12
                    color: root.cPrimary
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    color: "transparent"
                    border.width: 1
                    border.color: passInput.activeFocus ? root.cPrimary : root.cOnSurfaceVariant

                    TextField {
                        id: passInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        visible: netItem.needsPass && root.openSSID === netItem.ssid
                        placeholderText: "passphrase"
                        placeholderTextColor: Qt.rgba(root.cOnSurfaceVariant.r, root.cOnSurfaceVariant.g, root.cOnSurfaceVariant.b, 0.6)
                        echoMode: TextInput.Password
                        color: root.cOnSurface
                        font.family: root.mono
                        font.pixelSize: 12
                        background: Item {}

                        onAccepted: netItem.confirmPass()
                        Keys.onEscapePressed: netItem.cancelPass()
                    }
                }

                Text {
                    text: "[ok]"
                    font.family: root.mono
                    font.pixelSize: 11
                    color: passInput.text.length > 0 ? root.cPrimary : root.cOnSurfaceVariant
                    opacity: passInput.text.length > 0 ? 1 : 0.4

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        enabled: passInput.text.length > 0
                        cursorShape: Qt.PointingHandCursor
                        onClicked: netItem.confirmPass()
                    }
                }

                Text {
                    text: "[x]"
                    font.family: root.mono
                    font.pixelSize: 11
                    color: cancelArea.containsMouse ? root.cOnSurface : root.cOnSurfaceVariant

                    MouseArea {
                        id: cancelArea
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: netItem.cancelPass()
                    }
                }
            }
        }

        MouseArea {
            id: itemArea
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 30
            z: -1
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: netItem.activate()
        }
    }

    component SectionLabel: Text {
        required property string title
        text: title
        font.family: root.mono
        font.pixelSize: 10
        font.letterSpacing: 1
        color: root.cOnSurfaceVariant
        opacity: 0.85
    }

    FocusScope {
        id: panelContent
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            if (root.openSSID !== "") root.openSSID = ""
            else root.shouldShow = false
        }

        HoverHandler {
            id: hoverHandler
            onHoveredChanged: {
                if (hovered) closeTimer.stop()
                else if (root.shouldShow && root.openSSID === "") closeTimer.restart()
            }
        }

        Timer {
            id: closeTimer
            interval: 400
            onTriggered: if (!hoverHandler.hovered && root.openSSID === "") root.shouldShow = false
        }

        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: {
                if (root.openSSID !== "") root.openSSID = ""
                else root.shouldShow = false
            }
        }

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
                spacing: 8

                // ---- top frame: ⌐ wifi ─── ¬ ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Corner { isTop: true; isLeft: true }

                    Text {
                        text: "wifi"
                        font.family: root.mono
                        font.pixelSize: 12
                        font.letterSpacing: 1
                        color: root.cPrimary
                    }

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 2; color: root.cPrimary }

                    Corner { isTop: true; isLeft: false }
                }

                // ---- status + [on]/[off] ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.leftMargin: 12
                        Layout.fillWidth: true
                        text: root.network.active ? root.network.active.ssid
                            : (root.network.wifiEnabled ? "not connected" : "off")
                        font.family: root.mono
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: root.network.active ? root.cOnSurface : root.cOnSurfaceVariant
                        elide: Text.ElideRight
                    }

                    // square toggle: accent when on, muted when off
                    Rectangle {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 20
                        color: root.network.wifiEnabled
                            ? root.cPrimary
                            : Qt.rgba(root.cOnSurfaceVariant.r, root.cOnSurfaceVariant.g, root.cOnSurfaceVariant.b, 0.25)

                        Rectangle {
                            width: 14; height: 14
                            anchors.verticalCenter: parent.verticalCenter
                            x: root.network.wifiEnabled ? parent.width - width - 3 : 3
                            color: root.network.wifiEnabled ? root.cSurface : root.cOnSurfaceVariant
                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.network.toggleWifi()
                        }
                    }
                }

                // ---- metrics: two compact rows ----
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    visible: root.network.wifiEnabled

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        spacing: 14
                        Metric {
                            Layout.fillWidth: true
                            label: "ping"
                            value: root.network.pingMs >= 0 ? root.network.pingMs.toFixed(0) + "ms" : "--"
                        }
                        Metric {
                            Layout.fillWidth: true
                            label: "loss"
                            value: root.network.packetLoss + "%"
                        }
                        Metric {
                            Layout.fillWidth: true
                            label: "down"
                            value: root.fmtRate(root.network.downRate)
                        }
                        Metric {
                            Layout.fillWidth: true
                            label: "up"
                            value: root.fmtRate(root.network.upRate)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        spacing: 14
                        Metric {
                            Layout.fillWidth: true
                            label: "ip"
                            value: root.network.ipAddress || "--"
                        }
                        Metric {
                            Layout.fillWidth: true
                            label: "gw"
                            value: root.network.gateway || "--"
                        }
                    }
                }

                // ---- scan line ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.leftMargin: 12
                        text: root.network.scanning ? "[scanning..]" : "[ scan ]"
                        font.family: root.mono
                        font.pixelSize: 12
                        color: root.network.scanning ? root.cPrimary : root.cOnSurface
                        opacity: root.network.wifiEnabled ? 1 : 0.45

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            enabled: root.network.wifiEnabled
                            onClicked: root.network.rescanWifi()
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                // ---- sections: known + other, scrollable ----
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(sectionColumn.implicitHeight, 260)
                    visible: root.network.wifiEnabled
                    clip: true

                    Flickable {
                        id: sectionFlick
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: sectionColumn.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        ScrollBar.vertical: ScrollBar {
                            policy: parent.contentHeight > parent.height
                                ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        }

                        ColumnLayout {
                            id: sectionColumn
                            width: parent.width
                            spacing: 0

                            SectionLabel {
                                title: "-- known networks (" + root.knownNetworks.length + ") --"
                                visible: root.knownNetworks.length > 0
                                Layout.leftMargin: 12
                            }

                            ListView {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.knownNetworks.length * 30
                                    + (root.knownNetworks.some(n => n.ssid === root.openSSID) ? 34 : 0)
                                spacing: 0
                                interactive: false
                                model: root.knownNetworks
                                delegate: NetRow {}
                                visible: root.knownNetworks.length > 0
                            }

                            SectionLabel {
                                title: "-- other networks (" + root.otherNetworks.length + ") --"
                                visible: root.otherNetworks.length > 0
                                Layout.leftMargin: 12
                                Layout.topMargin: 6
                            }

                            ListView {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.otherNetworks.length * 30
                                    + (root.otherNetworks.some(n => n.ssid === root.openSSID) ? 34 : 0)
                                spacing: 0
                                interactive: false
                                model: root.otherNetworks
                                delegate: NetRow {}
                                visible: root.otherNetworks.length > 0
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.topMargin: 14
                                Layout.bottomMargin: 14
                                visible: root.sortedNetworks.length === 0
                                text: "no networks found"
                                font.family: root.mono
                                font.pixelSize: 12
                                color: root.cOnSurfaceVariant
                            }
                        }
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
                        color: settingsArea.containsMouse ? root.cOnSurface : root.cOnSurfaceVariant

                        MouseArea {
                            id: settingsArea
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