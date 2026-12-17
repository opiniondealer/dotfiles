// Weather popup panel — TUI/terminal aesthetic (same family as VolumePanel):
// corner-tick frame, inline lowercase title, mono metrics, dashed divider,
// 3-day text forecast. Data via services/weather-fetch.py (wttr.in cache).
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
        if (code < 0) return "\uDB81\uDD90"
        if (code >= 900) return "\uDB81\uDD90"
        if (code >= 803) return "\uDB81\uDD90"
        if (code >= 801) return "\uDB81\uDD95"
        if (code >= 800) return "\uDB81\uDDA8"
        if (code >= 700) return "\uDB81\uDD91"
        if (code >= 600) return "\uDB81\uDD98"
        if (code >= 500) return "\uDB81\uDD97"
        if (code >= 300) return "\uDB81\uDD92"
        if (code >= 200) return "\uDB81\uDE7E"
        return "\uDB81\uDD90"
    }

    function dayName(iso) {
        const d = new Date(iso + "T12:00:00")
        return ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"][d.getDay()]
    }

    readonly property string targetScreenName: QsServices.Hypr.focusedMonitorName
    screen: Quickshell.screens.find(s => s.name === targetScreenName)
        ?? Quickshell.screens[0]

    anchors { top: true; left: true; right: true }
    margins {
        left: (screen.width - implicitWidth) / 2
        right: (screen.width - implicitWidth) / 2
        top: 54
    }

    implicitWidth: 400
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    visible: shouldShow || panel.opacity > 0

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
                width: parent.width - 32
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 16
                spacing: 10

                // ---- top frame: ⌐ weather ─── ¬ ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Corner { isTop: true; isLeft: true }

                    Text {
                        text: "weather"
                        font.family: root.mono
                        font.pixelSize: 12
                        font.letterSpacing: 1
                        color: root.cPrimary
                    }

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 2; color: root.cPrimary }

                    Corner { isTop: true; isLeft: false }
                }

                // ---- big temp + icon + condition ----
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 12
                    spacing: 12

                    Text {
                        text: root.bigIcon
                        font.family: root.mdi
                        font.pixelSize: 44
                        color: root.cOnSurface
                    }

                    Text {
                        text: root.wxData ? root.wxData.temp + "°C" : "--"
                        font.family: root.mono
                        font.pixelSize: 36
                        font.weight: Font.Bold
                        color: root.cOnSurface
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: root.wxData ? root.wxData.desc.toLowerCase() : ""
                            font.family: root.mono
                            font.pixelSize: 13
                            color: root.cOnSurface
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: root.fetchError !== "" ? root.fetchError : root.location
                            font.family: root.mono
                            font.pixelSize: 11
                            color: root.cOnSurfaceVariant
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                // ---- metrics line ----
                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 12
                    text: root.wxData
                        ? "feels " + root.wxData.feels + "°  wind " + root.wxData.wind + "km/h " + (root.wxData.winddir || "") + "  humid " + root.wxData.humidity + "%"
                        : ""
                    font.family: root.mono
                    font.pixelSize: 11
                    color: root.cOnSurfaceVariant
                }

                // ---- dashed divider ----
                Text {
                    Layout.fillWidth: true
                    text: Array(60).join("-")
                    font.family: root.mono
                    font.pixelSize: 10
                    color: root.cPrimary
                    opacity: 0.6
                    elide: Text.ElideRight
                }

                // ---- 3-day forecast ----
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 12
                    Layout.rightMargin: 12
                    spacing: 0

                    Repeater {
                        model: root.wxData ? root.wxData.forecast : []

                        Item {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    text: root.iconFor(modelData.code)
                                    font.family: root.mdi
                                    font.pixelSize: 16
                                    color: root.cOnSurface
                                }

                                Text {
                                    text: root.dayName(modelData.date)
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    color: root.cOnSurfaceVariant
                                }

                                Text {
                                    text: modelData.max + "/" + modelData.min + "°"
                                    font.family: root.mono
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: root.cOnSurface
                                }
                            }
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