pragma Singleton

import Quickshell
import Quickshell.Hyprland
import QtQuick 6.8

Singleton {
    id: root

    readonly property var toplevels: Hyprland.toplevels
    readonly property var workspaces: Hyprland.workspaces
    readonly property var monitors: Hyprland.monitors

    readonly property var activeToplevel: Hyprland.activeToplevel
    readonly property var focusedWorkspace: Hyprland.focusedWorkspace
    // Hyprland.focusedMonitor is an object whose identity changes without a
    // notifyable property change, so plain var bindings over it can go stale
    // (a popup would keep rendering on the monitor it first opened on). Track
    // the name instead: focusedMonitorName is a string that re-evaluates when
    // the focus event arrives, and anything binding to it stays reactive.
    readonly property var focusedMonitorObj: Hyprland.focusedMonitor
    readonly property string focusedMonitorName: {
        const m = Hyprland.focusedMonitor
        if (m) return m.name
        // fall back to activeToplevel's monitor when none is focused
        return activeToplevel?.screen?.name ?? ""
    }
    readonly property int activeWsId: focusedWorkspace?.id ?? 1

    function dispatch(request: string): void {
        Hyprland.dispatch(request);
    }

    function monitorFor(screen: var): var {
        return Hyprland.monitorFor(screen);
    }

    // Get occupied workspaces (workspaces with windows)
    function getOccupiedWorkspaces(): var {
        const occupied = {};
        for (const ws of workspaces.values) {
            occupied[ws.id] = (ws.lastIpcObject?.windows ?? 0) > 0;
        }
        return occupied;
    }

    // Refresh timer to ensure updates when events are missed
    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: {
            Hyprland.refreshWorkspaces();
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: var): void {
            const n = event.name;
            if (n.endsWith("v2"))
                return;

            // More aggressive refresh for workspace changes
            if (["workspace", "moveworkspace", "activespecial", "focusedmon", "activewindow"].includes(n)) {
                Hyprland.refreshWorkspaces();
                Hyprland.refreshMonitors();
            } else if (["openwindow", "closewindow", "movewindow"].includes(n)) {
                Hyprland.refreshToplevels();
                Hyprland.refreshWorkspaces();
            } else if (n.includes("workspace")) {
                Hyprland.refreshWorkspaces();
            } else if (n.includes("window")) {
                Hyprland.refreshToplevels();
                Hyprland.refreshWorkspaces();
            }
        }
    }
}
