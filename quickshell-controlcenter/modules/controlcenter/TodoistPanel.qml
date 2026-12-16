// Todoist popup panel: task list due today + overdue, quick add, and task
// completion. Anchored under the waybar todoist icon, follows the focused
// monitor like the other panels. Data comes from the Todoist API through the
// same env file the waybar pill uses.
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
    readonly property color cSurfaceContainer: pywal.surfaceContainer
    readonly property color cSurfaceContainerHigh: pywal.surfaceContainerHigh
    readonly property color cPrimary: pywal.primary
    readonly property color cOnSurface: pywal.foreground
    readonly property color cOnSurfaceVariant: pywal.onSurfaceMuted
    readonly property color cWarning: pywal.warning
    readonly property color cDestructive: pywal.destructive

    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property string mdi: "Material Design Icons"

    property bool shouldShow: false
    property bool inputOpen: false

    // ---- Data model: fetched via a single python script ----
    // Output JSON array: [{id, content, due, overdue, priority}]
    property var tasks: []
    property string fetchError: ""
    property bool loading: false

    readonly property int taskCount: tasks.length
    readonly property bool hasOverdue: tasks.some(t => t.overdue)

    // Follow the focused monitor.
    readonly property string targetScreenName: QsServices.Hypr.focusedMonitorName
    screen: Quickshell.screens.find(s => s.name === targetScreenName)
        ?? Quickshell.screens[0]

    anchors { top: true; left: true; right: true }
    // Panel di TENGAH (di bawah pill clock/todoist).
    margins {
        left: (screen.width - implicitWidth) / 2
        right: (screen.width - implicitWidth) / 2
        top: 54
    }

    implicitWidth: 344
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    visible: shouldShow || panel.opacity > 0

    // Jangan ambil exclusive zone: window gak boleh kegeser pas panel muncul.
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

    // ---- Fetch: python one-shot writing JSON to stdout ----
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

    // ---- Mutations: complete / add, then refetch ----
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
        if (task.overdue) return "OVERDUE"
        if (!task.due) return ""
        // due is ISO date; show "today" for today
        const today = new Date().toISOString().substring(0, 10)
        if (task.due === today) return "today"
        return task.due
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
                width: parent.width - 36
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 18
                spacing: 12

                // ---- Header: icon + count + add button ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: root.fetchError !== "" ? "󰐥" : root.taskCount === 0 ? "󰄬" : root.hasOverdue ? "󰗜" : "󰄩"
                        font.family: root.mdi
                        font.pixelSize: 20
                        color: root.fetchError !== "" ? root.cDestructive
                            : root.taskCount === 0 ? root.cOnSurfaceVariant
                            : root.hasOverdue ? root.cWarning
                            : root.cPrimary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "Todoist"
                            font.family: root.mono
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            color: root.cOnSurface
                        }

                        Text {
                            text: root.fetchError !== "" ? root.fetchError
                                : root.taskCount === 0 ? "Nothing due"
                                : root.hasOverdue
                                    ? root.taskCount + " task(s) - overdue!"
                                    : root.taskCount + " task(s) due today"
                            font.family: root.mono
                            font.pixelSize: 10
                            font.letterSpacing: 0.8
                            color: root.hasOverdue ? root.cWarning : root.cOnSurfaceVariant
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    // Add-task button (opens the inline input)
                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        color: addArea.containsMouse
                            ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.08)
                            : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: ""
                            font.family: root.mdi
                            font.pixelSize: 16
                            color: root.inputOpen ? root.cPrimary : root.cOnSurfaceVariant
                        }

                        MouseArea {
                            id: addArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.inputOpen = !root.inputOpen
                                if (root.inputOpen) Qt.callLater(taskInput.forceActiveFocus)
                            }
                        }
                    }
                }

                // ---- Inline add-task input ----
                RowLayout {
                    visible: root.inputOpen
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        color: root.cSurfaceContainer
                        border.width: 1
                        border.color: taskInput.activeFocus ? root.cPrimary : root.cSurfaceContainerHigh

                        TextField {
                            id: taskInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            placeholderText: "New task (today)"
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

                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        color: taskInput.text.trim().length > 0
                            ? root.cPrimary
                            : Qt.rgba(root.cPrimary.r, root.cPrimary.g, root.cPrimary.b, 0.35)

                        Text {
                            anchors.centerIn: parent
                            text: ""
                            font.family: root.mdi
                            font.pixelSize: 15
                            color: taskInput.text.trim().length > 0 ? "#0e0e0e" : root.cOnSurfaceVariant
                        }

                        MouseArea {
                            anchors.fill: parent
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

                // ---- Divider ----
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.08)
                }

                // ---- Task list ----
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.taskCount > 0
                        ? Math.min(taskList.contentHeight + 8, 320)
                        : 80
                    clip: true

                    ListView {
                        id: taskList
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 2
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
                            height: 44
                            color: taskArea.pressed
                                ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.12)
                                : taskArea.containsMouse
                                    ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.06)
                                    : "transparent"
                            Behavior on color { ColorAnimation { duration: 150 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                // Priority dot: p4 gray .. p1 red-ish
                                Rectangle {
                                    Layout.preferredWidth: 8
                                    Layout.preferredHeight: 8
                                    radius: 4
                                    color: {
                                        const p = taskItem.modelData.priority || 1
                                        if (p >= 4) return root.cDestructive
                                        if (p === 3) return root.cWarning
                                        if (p === 2) return root.cPrimary
                                        return root.cOnSurfaceVariant
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        Layout.fillWidth: true
                                        text: taskItem.modelData.content
                                        font.family: root.mono
                                        font.pixelSize: 12
                                        color: root.cOnSurface
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: taskItem.modelData.due !== undefined
                                        text: root.fmtDue(taskItem.modelData)
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        color: taskItem.modelData.overdue ? root.cWarning : root.cOnSurfaceVariant
                                    }
                                }

                                // Complete button (check)
                                Rectangle {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    color: doneArea.containsMouse
                                        ? Qt.rgba(root.cPrimary.r, root.cPrimary.g, root.cPrimary.b, 0.15)
                                        : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: ""
                                        font.family: root.mdi
                                        font.pixelSize: 14
                                        color: root.cPrimary
                                    }

                                    MouseArea {
                                        id: doneArea
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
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

                    // Empty / error / loading state
                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: root.taskCount === 0
                        spacing: 6

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.loading ? "" : root.fetchError !== "" ? "󰐥" : "󰄬"
                            font.family: root.mdi
                            font.pixelSize: 24
                            color: root.fetchError !== "" ? root.cDestructive : root.cOnSurfaceVariant
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.loading ? "Loading..." : root.fetchError !== "" ? root.fetchError : "Nothing due today"
                            font.family: root.mono
                            font.pixelSize: 11
                            color: root.cOnSurfaceVariant
                        }
                    }
                }

                // ---- Footer ----
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    color: openAppArea.containsMouse
                        ? Qt.rgba(root.cOnSurface.r, root.cOnSurface.g, root.cOnSurface.b, 0.08)
                        : "transparent"

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "󰐎"
                            font.family: root.mdi
                            font.pixelSize: 13
                            color: root.cOnSurfaceVariant
                        }

                        Text {
                            text: "Open Todoist"
                            font.family: root.mono
                            font.pixelSize: 11
                            color: root.cOnSurfaceVariant
                        }
                    }

                    MouseArea {
                        id: openAppArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const app = "$HOME/apps/todoist.AppImage".replace("$HOME", Qt.resolvedUrl("../..").toString())
                            Quickshell.execDetached(["bash", "-c", "APP=$HOME/apps/todoist.AppImage; if [ -x $APP ]; then $APP >/dev/null 2>&1 & else notify-send Todoist 'App not found'; fi"])
                            root.shouldShow = false
                        }
                    }
                }
            }
        }
    }
}
