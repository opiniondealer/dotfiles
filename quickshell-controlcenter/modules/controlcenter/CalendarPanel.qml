// Calendar popup — TUI/terminal aesthetic (same family as VolumePanel):
// corner-tick frame, mono month header with < > nav, weekday row, 7-col grid.
// Today accented and underlined; adjacent-month days dimmed.
//   quickshell ipc -p ~/.config/quickshell-controlcenter call calendar toggle

import QtQuick 6.8
import QtQuick.Layouts 6.8
import Quickshell
import Quickshell.Wayland
import "../../services" as QsServices
import "../../components/effects"

PanelWindow {
    id: root

    readonly property var pywal: QsServices.Pywal

    readonly property color cSurface: pywal.surface
    readonly property color cPrimary: pywal.primary
    readonly property color cOnSurface: pywal.foreground
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted
    readonly property color cDim: "#4a4a4a"

    readonly property string mono: "JetBrainsMono Nerd Font"

    property bool shouldShow: false

    property int todayYear: new Date().getFullYear()
    property int todayMonth: new Date().getMonth()
    property int todayDay: new Date().getDate()

    property int viewYear: todayYear
    property int viewMonth: todayMonth

    Timer {
        interval: 30000
        running: root.shouldShow
        repeat: true
        onTriggered: {
            const now = new Date()
            root.todayYear = now.getFullYear()
            root.todayMonth = now.getMonth()
            root.todayDay = now.getDate()
        }
    }

    readonly property var monthNames: [
        "JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
        "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"
    ]
    readonly property var weekdayNames: ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

    readonly property var weeks: {
        const y = viewYear, m = viewMonth
        const first = new Date(y, m, 1)
        const lead = (first.getDay() + 6) % 7
        const daysInMonth = new Date(y, m + 1, 0).getDate()
        const cells = []
        for (let i = lead; i > 0; i--) {
            const d = new Date(y, m, 1 - i)
            cells.push({ day: d.getDate(), other: true })
        }
        for (let d = 1; d <= daysInMonth; d++)
            cells.push({ day: d, other: false })
        let next = 1
        while (cells.length % 7 !== 0)
            cells.push({ day: next++, other: true })

        const out = []
        for (let i = 0; i < cells.length; i += 7)
            out.push(cells.slice(i, i + 7))
        return out
    }

    function cellIsToday(cell) {
        if (!cell || cell.other) return false
        return viewYear === todayYear
            && viewMonth === todayMonth
            && cell.day === todayDay
    }

    function shiftMonth(delta) {
        let m = viewMonth + delta
        let y = viewYear
        while (m < 0) { m += 12; y -= 1 }
        while (m > 11) { m -= 12; y += 1 }
        viewMonth = m
        viewYear = y
    }

    function goToday() {
        viewYear = todayYear
        viewMonth = todayMonth
    }

    function refreshToday(): void {
        const now = new Date()
        todayYear = now.getFullYear()
        todayMonth = now.getMonth()
        todayDay = now.getDate()
    }

    function toggle(): void {
        root.shouldShow = !root.shouldShow
        if (root.shouldShow) {
            refreshToday()
            goToday()
        }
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

    implicitWidth: 360
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    visible: shouldShow || panel.opacity > 0

    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: shouldShow ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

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
        Keys.onLeftPressed: root.shiftMonth(-1)
        Keys.onRightPressed: root.shiftMonth(1)
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Home) {
                root.goToday()
                event.accepted = true
            }
        }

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

            WheelHandler {
                onWheel: (event) => root.shiftMonth(event.angleDelta.y > 0 ? -1 : 1)
            }

            ColumnLayout {
                id: content
                width: parent.width - 32
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 16
                spacing: 8

                // ---- top frame: ⌐ calendar ─── ¬ ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Corner { isTop: true; isLeft: true }

                    Text {
                        text: "calendar"
                        font.family: root.mono
                        font.pixelSize: 12
                        font.letterSpacing: 1
                        color: root.cPrimary
                    }

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 2; color: root.cPrimary }

                    Corner { isTop: true; isLeft: false }
                }

                // ---- nav row: <  MONTH YEAR  > ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        text: "[<]"
                        font.family: root.mono
                        font.pixelSize: 12
                        color: prevArea.containsMouse ? root.cPrimary : root.cOnSurfaceVariant

                        MouseArea {
                            id: prevArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.shiftMonth(-1)
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.monthNames[root.viewMonth] + " " + root.viewYear
                        font.family: root.mono
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        color: root.cOnSurface
                    }

                    Text {
                        text: "[>]"
                        font.family: root.mono
                        font.pixelSize: 12
                        color: nextArea.containsMouse ? root.cPrimary : root.cOnSurfaceVariant

                        MouseArea {
                            id: nextArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.shiftMonth(1)
                        }
                    }
                }

                // ---- weekday header ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Repeater {
                        model: root.weekdayNames

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            font.family: root.mono
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: modelData === "SU" ? root.cPrimary : root.cOnSurfaceVariant
                        }
                    }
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

                // ---- day grid ----
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Repeater {
                        model: root.weeks

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Repeater {
                                model: modelData

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 26

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.day
                                        font.family: root.mono
                                        font.pixelSize: 12
                                        font.weight: root.cellIsToday(modelData) ? Font.Bold : Font.Normal
                                        font.underline: root.cellIsToday(modelData)
                                        color: root.cellIsToday(modelData)
                                            ? root.cPrimary
                                            : (modelData.other ? root.cDim : root.cOnSurface)
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- today ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "[today]"
                        font.family: root.mono
                        font.pixelSize: 11
                        color: todayArea.containsMouse ? root.cPrimary : root.cOnSurfaceVariant

                        MouseArea {
                            id: todayArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.goToday()
                        }
                    }

                    Item { Layout.fillWidth: true }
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