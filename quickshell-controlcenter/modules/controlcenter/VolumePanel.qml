// Volume popup panel — TUI/terminal aesthetic (frame + corner ticks, block
// level bars with dithered remainder, radio-style device lists).
// Click/drag the bar to set level, scroll to nudge, click OUT/IN label to mute.
//   quickshell ipc -p ~/.config/quickshell-controlcenter call volume toggle

import QtQuick 6.8
import QtQuick.Layouts 6.8
import Quickshell
import Quickshell.Wayland
import "../../services" as QsServices
import "../../components/effects"

PanelWindow {
    id: root

    readonly property var pywal: QsServices.Pywal
    readonly property var audio: QsServices.Audio

    readonly property color cSurface: pywal.surface
    readonly property color cPrimary: pywal.primary          // #91c5ff frame
    readonly property color cOnSurface: pywal.foreground     // #fafafa
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted
    readonly property color cDestructive: pywal.scDestructive

    readonly property string mono: "JetBrainsMono Nerd Font"

    property bool shouldShow: false

    // Follow the focused monitor.
    readonly property string targetScreenName: QsServices.Hypr.focusedMonitorName
    screen: Quickshell.screens.find(s => s.name === targetScreenName)
        ?? Quickshell.screens[0]

    anchors { top: true; right: true }
    // bar tinggi 42px di y=0 - panel mulai di bawahnya
    margins { right: 12; top: 54 }

    implicitWidth: 340
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    visible: shouldShow || panel.opacity > 0

    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: shouldShow ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onShouldShowChanged: if (shouldShow) audio.listDevices()

    function toggle(): void {
        root.shouldShow = !root.shouldShow
    }

    // Shorten long ALSA names for the list ("Alder Lake ... Controller X" -> "X")
    function shortName(name) {
        return name.replace(/High Definition Audio Controller\s*/g, "")
                   .replace(/^Alder Lake [A-Z-]+\s*/, "")
                   .trim() || name
    }

    // ---- frame corner: 2px L-shaped tick ----
    component Corner: Item {
        property bool isTop: true
        property bool isLeft: true
        implicitWidth: 12
        implicitHeight: 12

        Rectangle {
            width: 12
            height: 2
            x: 0
            y: parent.isTop ? 0 : parent.height - 2
            color: root.cPrimary
        }
        Rectangle {
            width: 2
            height: 12
            x: parent.isLeft ? 0 : parent.width - 2
            y: 0
            color: root.cPrimary
        }
    }

    // ---- level bar: solid fill + dithered remainder ----
    component LevelBar: Item {
        id: bar
        property real value: 0
        property bool muted: false
        Layout.fillWidth: true
        Layout.preferredHeight: 20

        readonly property real clamped: Math.max(0, Math.min(1, value))

        Rectangle {
            width: bar.width * bar.clamped
            height: bar.height
            color: bar.muted ? root.cDestructive : root.cOnSurface
        }

        Canvas {
            x: bar.width * bar.clamped
            width: bar.width - x
            height: bar.height
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.fillStyle = Qt.rgba(1, 1, 1, 0.45)
                for (let yy = 0; yy < height; yy += 4) {
                    const off = ((yy / 4) % 2) * 2
                    for (let xx = off; xx < width; xx += 4)
                        ctx.fillRect(xx, yy, 2, 2)
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            onClicked: (m) => bar.setFromX(m.x + 4)
            onPositionChanged: (m) => { if (pressed) bar.setFromX(m.x + 4) }
        }

        WheelHandler {
            onWheel: (e) => bar.nudge(e.angleDelta.y > 0 ? 0.02 : -0.02)
        }

        function setFromX(px) {
            bar.value = Math.max(0, Math.min(1, px / (bar.width + 8)))
            bar.commit(bar.value)
        }
        function nudge(d) { bar.commit(Math.max(0, Math.min(1.5, bar.value + d))) }
        signal commit(real v)
    }

    // ---- device row: ▸ gutter + radio + name ----
    component DeviceRow: Rectangle {
        id: devRow
        required property var modelData
        property bool isSource: false
        Layout.fillWidth: true
        Layout.preferredHeight: 26
        color: devArea.containsMouse
            ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.06)
            : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 30
            anchors.rightMargin: 8
            spacing: 0

            Text {
                Layout.preferredWidth: 18
                text: devRow.modelData.active ? "▸" : ""
                font.family: root.mono
                font.pixelSize: 12
                color: root.cPrimary
            }

            Text {
                text: devRow.modelData.active ? "(•) " : "( ) "
                font.family: root.mono
                font.pixelSize: 12
                color: devRow.modelData.active ? root.cPrimary : root.cOnSurfaceVariant
            }

            Text {
                Layout.fillWidth: true
                text: root.shortName(devRow.modelData.name)
                font.family: root.mono
                font.pixelSize: 12
                font.weight: devRow.modelData.active ? Font.Bold : Font.Normal
                color: devRow.modelData.active ? root.cPrimary : root.cOnSurfaceVariant
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: devArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            enabled: !devRow.modelData.active
            onClicked: {
                if (devRow.isSource) root.audio.setDefaultSource(devRow.modelData.id)
                else root.audio.setDefaultSink(devRow.modelData.id)
            }
        }
    }

    // ---- level row: LABEL | bar | percent ----
    component LevelRow: RowLayout {
        id: levelRow
        property string label
        property real value
        property bool muted: false
        Layout.fillWidth: true
        spacing: 10

        Text {
            Layout.preferredWidth: 28
            text: levelRow.label
            font.family: root.mono
            font.pixelSize: 13
            font.weight: Font.Bold
            color: levelRow.muted ? root.cDestructive : root.cOnSurface
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: levelRow.muteToggle()
            }
        }

        LevelBar {
            value: levelRow.value
            muted: levelRow.muted
            onCommit: (v) => levelRow.seek(v)
        }

        Text {
            Layout.preferredWidth: 46
            horizontalAlignment: Text.AlignRight
            text: levelRow.muted ? "MUTED" : Math.round(levelRow.value * 100) + "%"
            font.family: root.mono
            font.pixelSize: levelRow.muted ? 10 : 13
            font.weight: Font.Bold
            color: levelRow.muted ? root.cDestructive : root.cOnSurface
        }

        signal seek(real v)
        signal muteToggle()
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

        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: root.shouldShow = false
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
                spacing: 10

                // ---- top frame: ⌐ audio ─── ¬ ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Corner { isTop: true; isLeft: true }

                    Text {
                        text: "audio"
                        font.family: root.mono
                        font.pixelSize: 12
                        font.letterSpacing: 1
                        color: root.cPrimary
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 2
                        color: root.cPrimary
                    }

                    Corner { isTop: true; isLeft: false }
                }

                // ---- OUT ----
                LevelRow {
                    label: "OUT"
                    value: root.audio.volume
                    muted: root.audio.muted
                    onSeek: (v) => root.audio.setVolume(v)
                    onMuteToggle: root.audio.toggleMute()
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Repeater {
                        model: root.audio.sinks
                        DeviceRow { isSource: false }
                    }
                }

                Item { Layout.preferredHeight: 4 }

                // ---- IN ----
                LevelRow {
                    label: "IN"
                    value: root.audio.sourceVolume
                    muted: root.audio.sourceMuted
                    onSeek: (v) => root.audio.setSourceVolume(v)
                    onMuteToggle: root.audio.toggleSourceMute()
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Repeater {
                        model: root.audio.sources
                        DeviceRow { isSource: true }
                    }
                }

                // ---- bottom frame: ∟ ──── ⌐ ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Corner { isTop: false; isLeft: true }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 2
                        color: root.cPrimary
                    }

                    Corner { isTop: false; isLeft: false }
                }
            }
        }
    }
}