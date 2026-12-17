// Todoist popup panel — TUI/terminal aesthetic (same family as VolumePanel):
// corner-tick frame, mono task list with [done] markers, inline add prompt.
// Data from services/todoist-fetch.py (same API/env as the bar icon).
//   quickshell ipc -p ~/.config/quickshell-controlcenter call todoist toggle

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

    readonly property color cSurface: pywal.surface
    readonly property color cPrimary: pywal.primary
    readonly property color cOnSurface: pywal.foreground
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted
    readonly property color cDestructive: pywal.scDestructive

    readonly property string mono: "JetBrainsMono Nerd Font"

    property bool shouldShow: false
    property bool inputOpen: false

    property var tasks: []
    property string fetchError: ""
    property bool loading: false

    readonly property int taskCount: tasks.length
    readonly property bool hasOverdue: tasks.some(t => t.overdue)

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

    onShouldShowChanged: if (shouldShow) fetchTasks()

    function toggle(): void {
        root.shouldShow = !root.shouldShow
    }

    function fetchTasks(): void {
        root.loading = true
        fetchProc.running = true
    }

    Process {
        id: fetchProc
        command: ["python3", Qt.resolvedUrl("../../services/todoist-fetch.py").toString().replace("file://", "")]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                try {
                    const data = JSON.parse(text)
                    root.tasks = data.tasks || []
                    root.fetchError = data.error || ""
                } catch (e) {
                    root.fetchError = "bad json: " + e
                    root.tasks = []
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim().length > 0) root.fetchError = text.trim()
        }
    }

    function completeTask(id: string): void {
        mutProc.command = ["python3", Qt.resolvedUrl("../../services/todoist-fetch.py").toString().replace("file://", ""), "close", id]
        mutProc.running = true
    }

    function addTask(content: string): void {
        mutProc.command = ["python3", Qt.resolvedUrl("../../services/todoist-fetch.py").toString().replace("file://", ""), "add", content]
        mutProc.running = true
    }

    Process {
        id: mutProc
        onExited: root.fetchTasks()
    }

    function fmtDue(task): string {
        if (task.overdue) return "overdue"
        if (!task.due) return ""
        const today = new Date().toISOString().substring(0, 10)
        if (task.due === today) return "today"
        return task.due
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
        Keys.onEscapePressed: {
            if (root.inputOpen) root.inputOpen = false
            else root.shouldShow = false
        }

        HoverHandler {
            id: hoverHandler
            onHoveredChanged: {
                if (hovered) closeTimer.stop()
                else if (root.shouldShow && !root.inputOpen) closeTimer.restart()
            }
        }

        Timer {
            id: closeTimer
            interval: 400
            onTriggered: if (!hoverHandler.hovered && !root.inputOpen) root.shouldShow = false
        }

        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: {
                if (root.inputOpen) root.inputOpen = false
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
                spacing: 8

                // ---- top frame: ⌐ todoist ─── ¬ ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Corner { isTop: true; isLeft: true }

                    Text {
                        text: "todoist"
                        font.family: root.mono
                        font.pixelSize: 12
                        font.letterSpacing: 1
                        color: root.cPrimary
                    }

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 2; color: root.cPrimary }

                    Corner { isTop: true; isLeft: false }
                }

                // ---- summary line + [+] ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.leftMargin: 12
                        Layout.fillWidth: true
                        text: root.fetchError !== "" ? root.fetchError
                            : root.loading ? "loading.."
                            : root.taskCount === 0 ? "nothing due"
                            : root.taskCount + " task(s)" + (root.hasOverdue ? " - overdue!" : " due today")
                        font.family: root.mono
                        font.pixelSize: 12
                        color: root.fetchError !== "" || root.hasOverdue ? root.cDestructive : root.cOnSurfaceVariant
                        elide: Text.ElideRight
                    }

                    Text {
                        text: "[+]"
                        font.family: root.mono
                        font.pixelSize: 12
                        color: root.inputOpen ? root.cPrimary : root.cOnSurfaceVariant

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.inputOpen = !root.inputOpen
                                if (root.inputOpen) Qt.callLater(taskInput.forceActiveFocus)
                            }
                        }
                    }
                }

                // ---- inline add prompt: > [field] [ok] ----
                RowLayout {
                    visible: root.inputOpen
                    Layout.fillWidth: true
                    Layout.leftMargin: 12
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
                        border.color: taskInput.activeFocus ? root.cPrimary : root.cOnSurfaceVariant

                        TextField {
                            id: taskInput
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            placeholderText: "new task (today)"
                            placeholderTextColor: Qt.rgba(root.cOnSurfaceVariant.r, root.cOnSurfaceVariant.g, root.cOnSurfaceVariant.b, 0.6)
                            color: root.cOnSurface
                            font.family: root.mono
                            font.pixelSize: 12
                            background: Item {}

                            onAccepted: {
                                if (text.trim().length > 0) {
                                    root.addTask(text.trim())
                                    text = ""
                                    root.inputOpen = false
                                }
                            }
                            Keys.onEscapePressed: root.inputOpen = false
                        }
                    }

                    Text {
                        text: "[ok]"
                        font.family: root.mono
                        font.pixelSize: 11
                        color: taskInput.text.trim().length > 0 ? root.cPrimary : root.cOnSurfaceVariant
                        opacity: taskInput.text.trim().length > 0 ? 1 : 0.4

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            enabled: taskInput.text.trim().length > 0
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (taskInput.text.trim().length > 0) {
                                    root.addTask(taskInput.text.trim())
                                    taskInput.text = ""
                                    root.inputOpen = false
                                }
                            }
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

                // ---- task list ----
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.taskCount > 0
                        ? Math.min(taskList.contentHeight, 280)
                        : 50
                    clip: true

                    ListView {
                        id: taskList
                        anchors.fill: parent
                        spacing: 0
                        model: root.tasks
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ScrollBar.vertical: ScrollBar {
                            policy: parent.contentHeight > parent.height
                                ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        }

                        delegate: Rectangle {
                            id: taskItem
                            required property var modelData
                            width: ListView.view.width
                            height: 28
                            color: taskArea.containsMouse
                                ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.06)
                                : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 22
                                anchors.rightMargin: 8
                                spacing: 0

                                Text {
                                    text: taskItem.modelData.overdue ? "▸ " : "  "
                                    font.family: root.mono
                                    font.pixelSize: 12
                                    color: root.cDestructive
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: "[ ] " + taskItem.modelData.content
                                    font.family: root.mono
                                    font.pixelSize: 12
                                    color: root.cOnSurface
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: root.fmtDue(taskItem.modelData)
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    color: taskItem.modelData.overdue ? root.cDestructive : root.cOnSurfaceVariant
                                }

                                Text {
                                    text: "[done]"
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    color: doneArea.containsMouse ? root.cPrimary : root.cOnSurfaceVariant

                                    MouseArea {
                                        id: doneArea
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        z: 10
                                        onClicked: root.completeTask(taskItem.modelData.id)
                                    }
                                }
                            }

                            MouseArea {
                                id: taskArea
                                anchors.fill: parent
                                hoverEnabled: true
                                z: -1
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: root.taskCount === 0
                        text: root.loading ? "loading.." : "nothing due today"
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
                        text: "open todoist"
                        font.family: root.mono
                        font.pixelSize: 12
                        color: openAppArea.containsMouse ? root.cOnSurface : root.cOnSurfaceVariant

                        MouseArea {
                            id: openAppArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached(["bash", "-c", "APP=$HOME/apps/todoist.AppImage; if [ -x $APP ]; then $APP >/dev/null 2>&1 & else notify-send Todoist 'App not found'; fi"])
                                root.shouldShow = false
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