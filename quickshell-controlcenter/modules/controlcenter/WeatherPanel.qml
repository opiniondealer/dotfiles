// Weather popup panel (omarchy-style, Serialchiller palette): big icon + temp,
// location, FEELS/WIND/HUMID row, divider, 3-day forecast. Data via
// services/weather-fetch.py (wttr.in, cache shared with bar module).
//   quickshell ipc -p ~/.config/quickshell-controlcenter call weather toggle

import QtQuick 6.8
import QtQuick.Layouts 6.8
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../../services" as QsServices
import "../../components/effects"

PanelWindow {
    id: root

    readonly property var pywal: QsServices.Pywal

    readonly property color cSurface: pywal.surface
    readonly property color cSurfaceContainer: pywal.surfaceContainer
    readonly property color cOnSurface: pywal.foreground
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted
    readonly property color cPrimary: pywal.primary
    readonly property color cDestructive: pywal.scDestructive

    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property string mdi: "Material Design Icons"

    property bool shouldShow: false

    property var wxData: null
    property string fetchError: ""

    readonly property string bigIcon: wxData ? iconFor(wxData.code) : "󰖐"
    readonly property string location: wxData ? wxData.city + ", " + wxData.country : ""

    // WMO weatherCode -> MDI icon (render-tested set)
    function iconFor(code) {
        if (code < 0) return "\uDB81\uDD90"      // cloudy fallback
        if (code >= 900) return "\uDB81\uDD90"
        if (code >= 803) return "\uDB81\uDD90"      // 󰖐 cloudy
        if (code >= 801) return "\uDB81\uDD95"      // 󰖕 partly
        if (code >= 800) return "\uDB81\uDDA8"      // 󰖨 sun
        if (code >= 700) return "\uDB81\uDD91"      // 󰖑 fog
        if (code >= 600) return "\uDB81\uDD98"      // 󰖘 snow
        if (code >= 500) return "\uDB81\uDD97"      // 󰖗 rain
        if (code >= 300) return "\uDB81\uDD92"      // 󰖂 drizzle
        if (code >= 200) return "\uDB81\uDE7E"      // 󰙾 thunder
        return "\uDB81\uDD90"
    }

    function dayName(iso) {
        const d = new Date(iso + "T12:00:00")
        return ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"][d.getDay()]
    }

    // Follow the focused monitor.
    readonly property string targetScreenName: QsServices.Hypr.focusedMonitorName
    screen: Quickshell.screens.find(s => s.name === targetScreenName)
        ?? Quickshell.screens[0]

    anchors { top: true; left: true; right: true }
    // Centered under the weather+clock pill.
    margins {
        left: (screen.width - implicitWidth) / 2
        right: (screen.width - implicitWidth) / 2
        top: 54
    }

    implicitWidth: 400
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    visible: shouldShow || panel.opacity > 0

    // No exclusive zone: windows must not shift when the panel appears.
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: shouldShow ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onShouldShowChanged: if (shouldShow) fetchProc.running = true

    function toggle(): void {
        root.shouldShow = !root.shouldShow
    }

    Process {
        id: fetchProc
        command: ["python3", Qt.resolvedUrl("../../services/weather-fetch.py").toString().replace("file://", "")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text)
                    if (d.error) {
                        root.fetchError = d.error
                        root.wxData = null
                    } else {
                        root.fetchError = ""
                        root.wxData = d
                    }
                } catch (e) {
                    root.fetchError = "bad json"
                    root.wxData = null
                }
            }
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
            transformOrigin: Item.Top

            Behavior on opacity { NumberAnimation { duration: 180; easing.bezierCurve: Material3Anim.standard } }
            Behavior on scale { NumberAnimation { duration: 260; easing.bezierCurve: Material3Anim.springBounce } }

            MouseArea { anchors.fill: parent; onClicked: (mouse) => mouse.accepted = true }

            ColumnLayout {
                id: content
                width: parent.width - 20
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 18
                spacing: 14

                // ---- Top: big icon + temp | right: city, feels/wind/humid ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 24

                    // Big icon + temp
                    RowLayout {
                        spacing: 8

                        Text {
                            text: root.bigIcon
                            font.family: root.mdi
                            font.pixelSize: 52
                            color: root.cOnSurface
                        }

                        Text {
                            text: root.wxData ? root.wxData.temp : "--"
                            font.family: root.mono
                            font.pixelSize: 44
                            font.weight: Font.Light
                            color: root.cOnSurface
                        }

                        Text {
                            text: "°C"
                            font.family: root.mono
                            font.pixelSize: 16
                            color: root.cOnSurfaceVariant
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 12
                        }
                    }

                    // No fillWidth spacer: keep the two groups close.

                    // Location + metrics
                    ColumnLayout {
                        spacing: 4

                        RowLayout {
                            spacing: 6

                            Text {
                                text: root.fetchError !== "" ? root.fetchError : root.location
                                font.family: root.mono
                                font.pixelSize: 12
                                font.letterSpacing: 1
                                color: root.cOnSurfaceVariant
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            spacing: 18

                            ColumnLayout {
                                spacing: 2
                                Text { text: "FEELS"; font.family: root.mono; font.pixelSize: 9; font.letterSpacing: 1; color: root.cOnSurfaceVariant }
                                Text { text: root.wxData ? root.wxData.feels + "°C" : "--"; font.family: root.mono; font.pixelSize: 14; color: root.cOnSurface }
                            }

                            ColumnLayout {
                                spacing: 2
                                Text { text: "WIND"; font.family: root.mono; font.pixelSize: 9; font.letterSpacing: 1; color: root.cOnSurfaceVariant }
                                Text { text: root.wxData ? root.wxData.wind + " km/h" : "--"; font.family: root.mono; font.pixelSize: 14; color: root.cOnSurface }
                            }

                            ColumnLayout {
                                spacing: 2
                                Text { text: "HUMID"; font.family: root.mono; font.pixelSize: 9; font.letterSpacing: 1; color: root.cOnSurfaceVariant }
                                Text { text: root.wxData ? root.wxData.humidity + "%" : "--"; font.family: root.mono; font.pixelSize: 14; color: root.cOnSurface }
                            }
                        }
                    }
                }

                // ---- Divider ----
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.12)
                }

                // ---- 3-day forecast ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Repeater {
                        model: root.wxData ? root.wxData.forecast : []

                        // Equal-width cell, content centered: distributes the
                        // three days evenly across the panel width.
                        Item {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 10

                                Text {
                                    text: root.iconFor(modelData.code)
                                    font.family: root.mdi
                                    font.pixelSize: 22
                                    color: root.cOnSurface
                                }

                                ColumnLayout {
                                    spacing: 1

                                    Text {
                                        text: root.dayName(modelData.date)
                                        font.family: root.mono
                                        font.pixelSize: 9
                                        font.letterSpacing: 1
                                        color: root.cOnSurfaceVariant
                                    }

                                    Text {
                                        text: modelData.max + "° " + modelData.min + "°"
                                        font.family: root.mono
                                        font.pixelSize: 13
                                        color: root.cOnSurface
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
