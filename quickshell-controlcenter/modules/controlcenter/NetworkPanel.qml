// WiFi popup panel (dox-style): square corners everywhere, header with SSID
// + status, plain 2-column metrics rows, known/other network sections where
// only the active row has a card background, inline passphrase input inside
// unsaved secured rows, and a wifi toggle. Hover auto-close is suppressed
// while an input is open.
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
    readonly property color cSurfaceContainer: pywal.surfaceContainer
    readonly property color cSurfaceContainerHigh: pywal.surfaceContainerHigh
    readonly property color cPrimary: pywal.primary
    readonly property color cOnSurface: pywal.foreground
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted

    // Mockup-style mono font stack.
    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property string mdi: "Material Design Icons"

    property bool shouldShow: false
    // SSID of the row whose inline passphrase input is open (empty = none).
    property string openSSID: ""

    onShouldShowChanged: {
        if (shouldShow) network.startMetrics()
        else network.stopMetrics()
    }

    // Follow the focused monitor. Reading the name through a plain property
    // binding keeps this reactive: Hyprland.focusedMonitor changes notify the
    // binding, which re-resolves the matching Quickshell screen.
    readonly property string targetScreenName: QsServices.Hypr.focusedMonitorName
    screen: Quickshell.screens.find(s => s.name === targetScreenName)
        ?? Quickshell.screens[0]

    anchors { top: true; right: true }
    margins { right: 12; top: 12 }

    implicitWidth: 344
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    visible: shouldShow || panel.opacity > 0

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

    // ---- Metric row: muted label left, bold value right ----
    component MetricRow: Item {
        required property string label
        required property string value
        Layout.fillWidth: true
        Layout.preferredHeight: 18
        RowLayout {
            anchors.fill: parent
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: parent.parent.label
                font.family: root.mono
                font.pixelSize: 11
                color: root.cOnSurfaceVariant
            }
            Text {
                text: parent.parent.value
                font.family: root.mono
                font.pixelSize: 11
                font.weight: Font.Bold
                color: root.cOnSurface
            }
        }
    }

    // ---- Metric pair: two label/value rows side by side ----
    component MetricPair: RowLayout {
        property string labelA
        property string valueA
        property string labelB
        property string valueB
        Layout.fillWidth: true
        spacing: 16
        MetricRow { label: parent.labelA; value: parent.valueA }
        MetricRow { label: parent.labelB; value: parent.valueB }
    }

    // ---- Network row: square, card bg only when active; unsaved secured
    // rows expand an inline passphrase input instead of opening a dialog ----
    component NetRow: Rectangle {
        id: netItem
        required property var modelData
        readonly property bool isActive: modelData.active
        readonly property string ssid: modelData.ssid
        readonly property bool isSaved: root.network.isNetworkSaved(ssid)
        readonly property bool needsPass: !isActive && !isSaved && modelData.isSecure

        // Row click never disconnects: clicking the network you are already
        // on must not drop your session.
        function activate(): void {
            if (isActive) return
            if (isSaved || !modelData.isSecure) {
                root.network.connectToNetwork(ssid, "")
            } else {
                passInput.text = ""
                root.openSSID = netItem.ssid
                rowHeight.targetHeight = 44 + 44
                Qt.callLater(passInput.forceActiveFocus)
            }
        }

        width: ListView.view.width
        height: rowHeight.targetHeight
        Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        color: isActive
            ? (itemArea.pressed
                ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.14)
                : root.cSurfaceContainerHigh)
            : "transparent"
        Behavior on color { ColorAnimation { duration: 150 } }

        // Height animator lives outside delegate bindings for clarity.
        QtObject {
            id: rowHeight
            property int targetHeight: 44
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                Layout.leftMargin: netItem.isActive ? 12 : 6
                Layout.rightMargin: 12
                spacing: 10

                Text {
                    text: {
                        const s = netItem.modelData.strength
                        if (s >= 75) return "󰤨"
                        if (s >= 50) return "󰤥"
                        if (s >= 25) return "󰤢"
                        return "󰤟"
                    }
                    font.family: root.mdi
                    font.pixelSize: 17
                    color: netItem.isActive ? root.cPrimary : root.cOnSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: netItem.ssid
                        font.family: root.mono
                        font.pixelSize: 12
                        font.weight: netItem.isActive ? Font.Bold : Font.Normal
                        color: root.cOnSurface
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: netItem.isActive
                        text: "Connected"
                        font.family: root.mono
                        font.pixelSize: 10
                        color: root.cOnSurfaceVariant
                    }
                }

                Text {
                    visible: !netItem.isActive
                    text: netItem.modelData.strength + "%"
                    font.family: root.mono
                    font.pixelSize: 10
                    color: root.cOnSurfaceVariant
                    opacity: 0.7
                }

                Text {
                    visible: netItem.modelData.isSecure && !netItem.isActive
                    Layout.preferredWidth: 12
                    horizontalAlignment: Text.AlignHCenter
                    text: "󰌾"
                    font.family: root.mdi
                    font.pixelSize: 11
                    color: root.cOnSurfaceVariant
                    opacity: 0.7
                }

                // Forget button: only for saved (known) rows, sits right of
                // the lock icon. Deletes the connection profile; hidden for
                // unsaved rows so the lock has no click neighbour there.
                Text {
                    visible: netItem.isSaved && !netItem.isActive
                    Layout.preferredWidth: 16
                    horizontalAlignment: Text.AlignHCenter
                    text: "󰆴"
                    font.family: root.mdi
                    font.pixelSize: 12
                    color: forgetArea.containsMouse ? root.cOnSurface : root.cOnSurfaceVariant
                    opacity: forgetArea.containsMouse ? 1.0 : 0.7

                    MouseArea {
                        id: forgetArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        z: 10
                        onClicked: root.network.forgetNetwork(netItem.ssid)
                    }
                }
            }

            // Inline passphrase input (cp-input-pass style): square bordered
            // field + confirm check button.
            RowLayout {
                visible: netItem.needsPass && root.openSSID === netItem.ssid
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                Layout.leftMargin: 6
                Layout.rightMargin: 8
                Layout.bottomMargin: 6
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    color: root.cSurfaceContainer
                    border.width: 1
                    border.color: passInput.activeFocus ? root.cPrimary : root.cSurfaceContainerHigh

                    TextField {
                        id: passInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        visible: netItem.needsPass && root.openSSID === netItem.ssid
                        placeholderText: "Passphrase"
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

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    color: passInput.text.length > 0
                        ? root.cPrimary
                        : Qt.rgba(root.cPrimary.r, root.cPrimary.g, root.cPrimary.b, 0.35)

                    Text {
                        anchors.centerIn: parent
                        text: ""
                        font.family: root.mdi
                        font.pixelSize: 15
                        color: passInput.text.length > 0 ? "#0e0e0e" : root.cOnSurfaceVariant
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: passInput.text.length > 0
                        cursorShape: Qt.PointingHandCursor
                        onClicked: netItem.confirmPass()
                    }
                }

                // Cancel: dismiss without connecting.
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    color: cancelArea.containsMouse
                        ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.12)
                        : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: ""
                        font.family: root.mdi
                        font.pixelSize: 14
                        color: root.cOnSurfaceVariant
                    }

                    MouseArea {
                        id: cancelArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: netItem.cancelPass()
                    }
                }
            }
        }

        function confirmPass(): void {
            if (passInput.text.length === 0) return
            root.network.connectToNetwork(netItem.ssid, passInput.text)
            root.openSSID = ""
            rowHeight.targetHeight = 44
            passInput.text = ""
        }

        function cancelPass(): void {
            root.openSSID = ""
            rowHeight.targetHeight = 44
            passInput.text = ""
        }

        // Click strip covers only the 44px header of the row (not the
        // inline input below it). z: -1 puts it under the forget button
        // (z: 10) while passive Text items pass clicks through to it.
        MouseArea {
            id: itemArea
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 44
            z: -1
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: netItem.activate()
        }
    }

    // ---- Section header: small uppercase muted ----
    component SectionLabel: Text {
        required property string title
        text: title
        font.family: root.mono
        font.pixelSize: 10
        font.letterSpacing: 1.2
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
                width: parent.width - 36
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 18
                spacing: 12

                // ---- Header: icon + SSID/status + rescan + toggle ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: root.network.wifiEnabled ? "󰖩" : "󰖪"
                        font.family: root.mdi
                        font.pixelSize: 20
                        color: root.network.wifiEnabled ? root.cPrimary : root.cOnSurfaceVariant
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: root.network.active ? root.network.active.ssid
                                : (root.network.wifiEnabled ? "WiFi" : "WiFi off")
                            font.family: root.mono
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            color: root.cOnSurface
                            elide: Text.ElideRight
                        }

                        Text {
                            text: root.network.active ? "Connected"
                                : root.network.wifiEnabled ? "Not connected" : "Disabled"
                            font.family: root.mono
                            font.pixelSize: 10
                            font.letterSpacing: 0.8
                            color: root.cOnSurfaceVariant
                        }
                    }

                    // Rescan button (small icon)
                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        color: rescanArea.containsMouse
                            ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.08)
                            : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰑓"
                            font.family: root.mdi
                            font.pixelSize: 15
                            color: root.network.scanning ? root.cPrimary : root.cOnSurfaceVariant

                            RotationAnimation on rotation {
                                running: root.network.scanning
                                from: 0; to: 360; duration: 1000; loops: Animation.Infinite
                            }
                        }

                        MouseArea {
                            id: rescanArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: root.network.wifiEnabled
                            onClicked: root.network.rescanWifi()
                        }
                    }

                    // Wifi toggle: square, mockup style
                    Rectangle {
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 24
                        color: root.network.wifiEnabled
                            ? root.cPrimary
                            : Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.15)
                        Behavior on color { ColorAnimation { duration: 150 } }

                        Rectangle {
                            width: 18; height: 18
                            anchors.verticalCenter: parent.verticalCenter
                            x: root.network.wifiEnabled ? parent.width - width - 3 : 3
                            color: "#ffffff"
                            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.network.toggleWifi()
                        }
                    }
                }

                // ---- Metrics: plain label/value rows, 2 columns, 4 rows ----
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    visible: root.network.wifiEnabled

                    MetricPair {
                        labelA: "Ping"
                        valueA: root.network.pingMs >= 0 ? root.network.pingMs.toFixed(0) + " ms" : "--"
                        labelB: "Packet Loss"
                        valueB: root.network.packetLoss + "%"
                    }
                    MetricPair {
                        labelA: "Receiving"
                        valueA: root.fmtRate(root.network.downRate)
                        labelB: "Sending"
                        valueB: root.fmtRate(root.network.upRate)
                    }
                    MetricPair {
                        labelA: "Downloaded"
                        valueA: root.fmtTotal(root.network.totalDown)
                        labelB: "Uploaded"
                        valueB: root.fmtTotal(root.network.totalUp)
                    }
                    MetricPair {
                        labelA: "IP Address"
                        valueA: root.network.ipAddress || "--"
                        labelB: "Gateway"
                        valueB: root.network.gateway || "--"
                    }
                }

                // ---- Divider before sections ----
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.08)
                    visible: root.network.wifiEnabled
                }

                // ---- Sections: Known + Other, scrollable ----
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(sectionColumn.implicitHeight, 300)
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
                            spacing: 4

                            SectionLabel {
                                title: "KNOWN NETWORKS (" + root.knownNetworks.length + ")"
                                visible: root.knownNetworks.length > 0
                                Layout.leftMargin: 4
                            }

                            ListView {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.knownNetworks.length * 46
                                    + (root.knownNetworks.some(n => n.ssid === root.openSSID) ? 44 : 0)
                                spacing: 2
                                interactive: false
                                model: root.knownNetworks
                                delegate: NetRow {}
                                visible: root.knownNetworks.length > 0
                            }

                            SectionLabel {
                                title: "OTHER NETWORKS (" + root.otherNetworks.length + ")"
                                visible: root.otherNetworks.length > 0
                                Layout.leftMargin: 4
                                Layout.topMargin: 6
                            }

                            ListView {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.otherNetworks.length * 46
                                    + (root.otherNetworks.some(n => n.ssid === root.openSSID) ? 44 : 0)
                                spacing: 2
                                interactive: false
                                model: root.otherNetworks
                                delegate: NetRow {}
                                visible: root.otherNetworks.length > 0
                            }

                            // Empty state
                            ColumnLayout {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.topMargin: 20
                                Layout.bottomMargin: 20
                                visible: root.sortedNetworks.length === 0
                                spacing: 6

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "󰖪"
                                    font.family: root.mdi
                                    font.pixelSize: 26
                                    color: Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.2)
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "No networks found"
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    color: root.cOnSurfaceVariant
                                }
                            }
                        }
                    }
                }

                // ---- Footer: settings, subtle ----
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    color: settingsArea.containsMouse
                        ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.08)
                        : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "󰒓"
                            font.family: root.mdi
                            font.pixelSize: 13
                            color: root.cOnSurfaceVariant
                        }

                        Text {
                            text: "Settings"
                            font.family: root.mono
                            font.pixelSize: 11
                            color: root.cOnSurfaceVariant
                        }
                    }

                    MouseArea {
                        id: settingsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settingsProcess.running = true
                    }
                }
            }
        }
    }

    function fmtTotal(bytes: real): string {
        if (bytes < 1024) return Math.round(bytes) + " B"
        if (bytes < 1048576) return (bytes / 1024).toFixed(1) + " KB"
        if (bytes < 1073741824) return (bytes / 1048576).toFixed(1) + " MB"
        return (bytes / 1073741824).toFixed(2) + " GB"
    }
}
