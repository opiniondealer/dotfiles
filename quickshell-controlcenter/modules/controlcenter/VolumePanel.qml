// Volume popup panel: scroll slider for output volume + input volume, and
// device pickers (sinks/sources via wpctl). Square Serialchiller style,
// follows the focused monitor like the other panels.
//   quickshell ipc -p ~/.config/quickshell-controlcenter call volume toggle

import QtQuick 6.8
import QtQuick.Layouts 6.8
import QtQuick.Controls 6.8
import Quickshell
import Quickshell.Wayland
import "../../services" as QsServices
import "../../components/effects"

PanelWindow {
    id: root

    readonly property var pywal: QsServices.Pywal
    readonly property var audio: QsServices.Audio

    readonly property color cSurface: pywal.surface
    readonly property color cSurfaceContainer: pywal.surfaceContainer
    readonly property color cSurfaceContainerHigh: pywal.surfaceContainerHigh
    readonly property color cPrimary: pywal.primary
    readonly property color cOnSurface: pywal.foreground
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted
    readonly property color cDestructive: pywal.scDestructive

    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property string mdi: "Material Design Icons"

    property bool shouldShow: false

    // Follow the focused monitor.
    readonly property string targetScreenName: QsServices.Hypr.focusedMonitorName
    screen: Quickshell.screens.find(s => s.name === targetScreenName)
        ?? Quickshell.screens[0]

    anchors { top: true; right: true }
    margins { right: 12; top: 12 }

    implicitWidth: 344
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    visible: shouldShow || panel.opacity > 0

    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: shouldShow ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onShouldShowChanged: if (shouldShow) audio.listDevices()

    function toggle(): void {
        root.shouldShow = !root.shouldShow
    }

    function sinkIcon(): string {
        if (!audio.ready || audio.muted) return "󰸈"
        if (audio.percentage === 0) return "󰸈"
        if (audio.percentage < 33) return "󰕿"
        if (audio.percentage < 66) return "󰖀"
        return "󰕾"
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
                anchors.topMargin: 18
                spacing: 12

                component SliderRow: ColumnLayout {
                    id: sliderRow
                    property string title
                    property string iconGlyph
                    property string valueText
                    property real val
                    property bool isMuted
                    property var onSeek: (v) => {}
                    property var onMuteToggle: () => {}
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: sliderRow.iconGlyph
                            font.family: root.mdi
                            font.pixelSize: 18
                            color: sliderRow.isMuted ? root.cDestructive : root.cPrimary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: sliderRow.title
                            font.family: root.mono
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            font.letterSpacing: 0.5
                            color: root.cOnSurface
                        }

                        Text {
                            text: sliderRow.valueText
                            font.family: root.mono
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: root.cOnSurface
                        }

                        // Mute toggle
                        Text {
                            text: sliderRow.isMuted ? "󰝟" : "󰍬"
                            font.family: root.mdi
                            font.pixelSize: 14
                            color: sliderRow.isMuted ? root.cDestructive : root.cOnSurfaceVariant

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -6
                                cursorShape: Qt.PointingHandCursor
                                onClicked: sliderRow.onMuteToggle()
                            }
                        }
                    }

                    Rectangle {
                        id: track
                        Layout.fillWidth: true
                        Layout.preferredHeight: 14
                        color: root.cSurfaceContainerHigh
                        border.width: 1
                        border.color: root.cSurfaceContainer

                        // filled portion
                        Rectangle {
                            width: Math.max(0, parent.width * Math.min(1.0, sliderRow.val))
                            height: parent.height
                            color: sliderRow.isMuted ? root.cDestructive : root.cPrimary
                        }

                        // hover reveals the target position
                        Rectangle {
                            visible: trackArea.containsMouse && !trackArea.pressed
                            x: Math.max(0, Math.min(parent.width - 6, trackArea.mouseX - 3))
                            width: 6
                            height: parent.height
                            color: Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.25)
                        }

                        MouseArea {
                            id: trackArea
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => sliderRow.onSeek(mouse.x / parent.width)
                            onMouseXChanged: if (pressed) sliderRow.onSeek(mouseX / parent.width)
                        }
                    }
                }

                // ---- Output ----
                SliderRow {
                    title: "Output"
                    iconGlyph: root.sinkIcon()
                    valueText: root.audio.percentage + "%"
                    val: root.audio.volume
                    isMuted: root.audio.muted
                    onSeek: (v) => root.audio.setVolume(v * 1.0)
                    onMuteToggle: () => root.audio.toggleMute()
                }

                // ---- Sinks (output devices) ----
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "OUTPUT DEVICES (" + root.audio.sinks.length + ")"
                        font.family: root.mono
                        font.pixelSize: 9
                        font.letterSpacing: 1.2
                        color: root.cOnSurfaceVariant
                        opacity: 0.85
                    }

                    Repeater {
                        model: root.audio.sinks

                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 42
                            color: modelData.active
                                ? Qt.rgba(root.cPrimary.r, root.cPrimary.g, root.cPrimary.b, 0.08)
                                : devArea.containsMouse
                                    ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.06)
                                    : "transparent"

                            // accent bar for the active device
                            Rectangle {
                                visible: modelData.active
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 3
                                color: root.cPrimary
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: modelData.active ? 12 : 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Text {
                                    text: modelData.active ? "󰄬" : ""
                                    font.family: root.mdi
                                    font.pixelSize: 13
                                    color: root.cPrimary
                                    visible: modelData.active
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name.replace(/\bHigh Definition Audio Controller\b\s*/g, "").trim()
                                        || modelData.name
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.weight: modelData.active ? Font.Bold : Font.Normal
                                    color: modelData.active ? root.cPrimary : root.cOnSurface
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: modelData.active
                                    text: "ACTIVE"
                                    font.family: root.mono
                                    font.pixelSize: 8
                                    font.letterSpacing: 1
                                    color: root.cPrimary
                                    opacity: 0.9
                                }
                            }

                            MouseArea {
                                id: devArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (!modelData.active) root.audio.setDefaultSink(modelData.id)
                            }
                        }
                    }
                }

                // ---- Divider ----
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.08)
                }

                // ---- Input ----
                SliderRow {
                    title: "Input"
                    iconGlyph: root.audio.sourceMuted ? "󰍭" : "󰍬"
                    valueText: root.audio.sourcePercentage + "%"
                    val: root.audio.sourceVolume
                    isMuted: root.audio.sourceMuted
                    onSeek: (v) => root.audio.setSourceVolume(v * 1.0)
                    onMuteToggle: () => root.audio.toggleSourceMute()
                }

                // ---- Sources (input devices) ----
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "INPUT DEVICES (" + root.audio.sources.length + ")"
                        font.family: root.mono
                        font.pixelSize: 9
                        font.letterSpacing: 1.2
                        color: root.cOnSurfaceVariant
                        opacity: 0.85
                    }

                    Repeater {
                        model: root.audio.sources

                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 42
                            color: modelData.active
                                ? Qt.rgba(root.cPrimary.r, root.cPrimary.g, root.cPrimary.b, 0.08)
                                : srcArea.containsMouse
                                    ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.06)
                                    : "transparent"

                            Rectangle {
                                visible: modelData.active
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 3
                                color: root.cPrimary
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: modelData.active ? 12 : 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Text {
                                    text: modelData.active ? "󰄬" : ""
                                    font.family: root.mdi
                                    font.pixelSize: 13
                                    color: root.cPrimary
                                    visible: modelData.active
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name.replace(/\bHigh Definition Audio Controller\b\s*/g, "").trim()
                                        || modelData.name
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.weight: modelData.active ? Font.Bold : Font.Normal
                                    color: modelData.active ? root.cPrimary : root.cOnSurface
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: modelData.active
                                    text: "ACTIVE"
                                    font.family: root.mono
                                    font.pixelSize: 8
                                    font.letterSpacing: 1
                                    color: root.cPrimary
                                    opacity: 0.9
                                }
                            }

                            MouseArea {
                                id: srcArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (!modelData.active) root.audio.setDefaultSource(modelData.id)
                            }
                        }
                    }
                }
            }
        }
    }
}
