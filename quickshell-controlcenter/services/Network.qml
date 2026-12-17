pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "." as QsServices

Singleton {
    id: root

    readonly property list<AccessPoint> networks: []
    readonly property AccessPoint active: networks.find(n => n.active) ?? null
    property bool wifiEnabled: true
    readonly property bool scanning: rescanProc.running
    
    // Convenience properties for Control Center
    readonly property bool connected: active !== null
    readonly property string ssid: active?.ssid ?? "Not Connected"
    readonly property int signalStrength: active?.strength ?? 0
    
    property var savedNetworks: []
    
    // Consumer visibility control - set to false to pause polling when UI is hidden
    property bool pollingActive: true

    // ---- Live metrics (only sampled while a panel is open) ----
    // Ping uses a single persistent `ping -i 1` process (no fork storm);
    // rates are sampled from /proc/net/dev once per second.
    property bool metricsActive: false
    readonly property string ipAddress: _ipAddress
    readonly property string gateway: _gateway
    readonly property string wifiInterface: _iface
    property string _ipAddress: ""
    property string _gateway: ""
    property string _iface: ""
    property real pingMs: -1          // -1 = no reply yet
    property int packetLoss: 0        // percent since metrics started
    property real downRate: 0         // bytes/sec
    property real upRate: 0           // bytes/sec
    property int _pingOk: 0
    property int _pingLost: 0
    property real _lastRx: -1
    property real _lastTx: -1
    property real totalDown: 0      // cumulative bytes since boot
    property real totalUp: 0

    function startMetrics(): void {
        metricsActive = true
        _pingOk = 0
        _pingLost = 0
        packetLoss = 0
        pingMs = -1
        _lastRx = -1
        _lastTx = -1
        downRate = 0
        upRate = 0
        routeProc.running = true
    }

    function stopMetrics(): void {
        metricsActive = false
        pingProc.running = false
    }

    function _pingRestart(): void {
        if (!metricsActive || !_gateway) {
            pingProc.running = false
            return
        }
        pingProc.command = ["ping", "-i", "1", "-W", "1", _gateway]
        pingProc.running = false
        Qt.callLater(() => { if (metricsActive) pingProc.running = true })
    }

    function enableWifi(enabled: bool): void {
        const cmd = enabled ? "on" : "off";
        enableWifiProc.exec(["nmcli", "radio", "wifi", cmd]);
    }

    function toggleWifi(): void {
        const cmd = wifiEnabled ? "off" : "on";
        enableWifiProc.exec(["nmcli", "radio", "wifi", cmd]);
    }

    function rescanWifi(): void {
        rescanProc.running = true;
    }

    function connectToNetwork(ssid: string, password: string): void {
        // Validate SSID to prevent command injection
        if (!ssid || ssid.trim().length === 0) {
            QsServices.Logger.warn("Network", "Invalid SSID: empty")
            return
        }
        
        // Check for dangerous characters that could be used for injection
        const dangerousChars = [";", "`", "$", "|", "&", "\n", "\r", "\\"]
        for (let i = 0; i < dangerousChars.length; i++) {
            if (ssid.includes(dangerousChars[i])) {
                QsServices.Logger.warn("Network", "Invalid SSID: contains dangerous character")
                return
            }
        }
        
        QsServices.Logger.info("Network", `Connecting to: ${ssid} ${password.length > 0 ? "(with password)" : "(saved)"}`)
        
        if (password && password.length > 0) {
            // Connect to new network with password
            connectProc.exec(["nmcli", "dev", "wifi", "connect", ssid, "password", password]);
        } else {
            // Connect to saved network using connection name (which is usually the SSID)
            connectProc.exec(["nmcli", "connection", "up", "id", ssid]);
        }
    }

    function refreshSavedNetworks(): void {
        checkSavedProc.running = true;
    }
    
    function isNetworkSaved(ssid: string): bool {
        return savedNetworks.includes(ssid);
    }

    function forgetNetwork(ssid: string): void {
        if (!ssid || ssid.trim().length === 0) return
        QsServices.Logger.info("Network", `Forgetting network: ${ssid}`)
        forgetProc.exec(["nmcli", "connection", "delete", "id", ssid])
    }

    function disconnectFromNetwork(): void {
        if (active) {
            disconnectProc.exec(["nmcli", "connection", "down", active.ssid]);
        }
    }

    function getWifiStatus(): void {
        wifiStatusProc.running = true;
    }

    Process {
        running: true
        command: ["nmcli", "m"]

        stdout: SplitParser {
            onRead: getNetworks.running = true
        }
    }

    Process {
        id: wifiStatusProc

        running: true
        command: ["nmcli", "radio", "wifi"]

        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiEnabled = text.trim() === "enabled";
            }
        }
    }

    Process {
        id: enableWifiProc

        onExited: {
            root.getWifiStatus();
            getNetworks.running = true;
        }
    }

    Process {
        id: rescanProc

        command: ["nmcli", "dev", "wifi", "list", "--rescan", "yes"]

        onExited: {
            getNetworks.running = true;
        }
    }

    Process {
        id: connectProc
        stdout: SplitParser {
            onRead: data => {
                QsServices.Logger.debug("Network", `Connection output: ${data}`)
                getNetworks.running = true
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim().length > 0) {
                    QsServices.Logger.warn("Network", `Connection error: ${text.trim()}`)
                }
            }
        }
        onExited: (code, status) => {
            QsServices.Logger.debug("Network", `Connection exited code=${code} status=${status}`)
            getNetworks.running = true
        }
    }

    Process {
        id: forgetProc
        onExited: {
            refreshSavedNetworks()
            getNetworks.running = true
        }
    }

    Process {
        id: disconnectProc
        stdout: SplitParser {
            onRead: getNetworks.running = true
        }
    }
    
    Process {
        id: checkSavedProc
        
        command: ["nmcli", "-g", "NAME", "connection", "show"]

        stdout: StdioCollector {
            onStreamFinished: {
                root.savedNetworks = text.trim().split('\n').filter(n => n.length > 0);
                // Keep logs quiet during periodic refresh; only emit on actual changes.
                const current = root.savedNetworks
                const prev = root._prevSavedNetworks
                let changed = current.length !== prev.length
                if (!changed) {
                    for (let i = 0; i < current.length; i++) {
                        if (current[i] !== prev[i]) {
                            changed = true
                            break
                        }
                    }
                }
                if (changed) {
                    root._prevSavedNetworks = current.slice(0)
                    QsServices.Logger.debug("Network", `Saved networks: ${root.savedNetworks.length}`)
                }
            }
        }
    }

    property var _prevSavedNetworks: []
    
    // Default route: gateway + wifi interface, then the interface IP.
    Process {
        id: routeProc
        command: ["sh", "-c", "ip route show default; ip -4 addr show"]
        stdout: StdioCollector {
            onStreamFinished: {
                let gw = ""
                let iface = ""
                let ip = ""
                // `ip addr` prints "inet X/24 brd ... wlo1" (iface at the END,
                // not "inet X dev IFACE"), so take the IP from the default
                // route's `src` field and only fall back to scanning address
                // blocks for the interface header.
                let curIf = ""
                const lines = text.split("\n")
                for (const line of lines) {
                    const t = line.trim()
                    if (t.startsWith("default ") && !gw) {
                        const m = t.match(/default via (\S+) dev (\S+)/)
                        if (m) { gw = m[1]; iface = m[2] }
                        const sm = t.match(/\bsrc (\S+)/)
                        if (sm && !ip) ip = sm[1]
                    } else if (/^\d+: \S+:/.test(t)) {
                        const dm = t.match(/^\d+: (\S+):/)
                        if (dm) curIf = dm[1]
                    } else if (curIf && curIf === iface && t.startsWith("inet ") && !ip) {
                        const am = t.match(/inet (\S+)/)
                        if (am) ip = am[1]
                    }
                }
                const changed = gw !== root._gateway
                root._gateway = gw
                root._iface = iface
                root._ipAddress = ip
                if (changed || !pingProc.running) root._pingRestart()
            }
        }
    }

    // Persistent ping: one process, one reply parsed per second.
    Process {
        id: pingProc
        stdout: SplitParser {
            onRead: data => {
                const m = data.match(/time=(\d+\.?\d*)\s*ms/)
                if (m) {
                    root._pingOk++
                    root.pingMs = parseFloat(m[1])
                } else if (data.indexOf("Unreachable") !== -1 || data.indexOf("100% packet loss") !== -1) {
                    root._pingLost++
                }
                const total = root._pingOk + root._pingLost
                if (total > 0) root.packetLoss = Math.round(root._pingLost * 100 / total)
            }
        }
        onExited: {
            // Keep it alive while metrics are shown (e.g. dropped conn).
            if (root.metricsActive) Qt.callLater(root._pingRestart)
        }
    }

    // Per-second throughput sample from /proc/net/dev.
    Timer {
        interval: 1000
        running: root.metricsActive
        repeat: true
        onTriggered: rateProc.running = true
    }

    Process {
        id: rateProc
        command: ["cat", "/proc/net/dev"]
        stdout: StdioCollector {
            onStreamFinished: {
                let rx = 0
                let tx = 0
                const lines = text.split("\n")
                for (const line of lines) {
                    const t = line.trim()
                    if (t.indexOf(":") === -1) continue
                    const dev = t.substring(0, t.indexOf(":")).trim()
                    if (dev === "lo") continue
                    const f = t.substring(t.indexOf(":") + 1).trim().split(/\s+/)
                    rx += parseFloat(f[0]) || 0
                    tx += parseFloat(f[8]) || 0
                }
                if (root._lastRx >= 0) {
                    root.downRate = Math.max(0, rx - root._lastRx)
                    root.upRate = Math.max(0, tx - root._lastTx)
                }
                root.totalDown = rx
                root.totalUp = tx
                root._lastRx = rx
                root._lastTx = tx
            }
        }
    }

    Component.onCompleted: {
        refreshSavedNetworks();
    }
    
    Timer {
        interval: 10000 // Update saved networks every 10 seconds
        running: root.pollingActive  // Pause when no consumer is visible
        repeat: true
        onTriggered: refreshSavedNetworks()
    }

    Process {
        id: getNetworks

        running: true
        command: ["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "d", "w"]

        stdout: StdioCollector {
            onStreamFinished: {
                const PLACEHOLDER = "STRINGWHICHHOPEFULLYWONTBEUSED";
                const rep = new RegExp("\\\\:", "g");
                const rep2 = new RegExp(PLACEHOLDER, "g");

                const allNetworks = text.trim().split("\n").map(n => {
                    const net = n.replace(rep, PLACEHOLDER).split(":");
                    return {
                        active: net[0] === "yes",
                        strength: parseInt(net[1]),
                        frequency: parseInt(net[2]),
                        ssid: net[3]?.replace(rep2, ":") ?? "",
                        bssid: net[4]?.replace(rep2, ":") ?? "",
                        security: net[5] ?? ""
                    };
                }).filter(n => n.ssid && n.ssid.length > 0);

                // Group networks by SSID and prioritize connected ones
                const networkMap = new Map();
                for (const network of allNetworks) {
                    const existing = networkMap.get(network.ssid);
                    if (!existing) {
                        networkMap.set(network.ssid, network);
                    } else {
                        // Prioritize active/connected networks
                        if (network.active && !existing.active) {
                            networkMap.set(network.ssid, network);
                        } else if (!network.active && !existing.active) {
                            // If both are inactive, keep the one with better signal
                            if (network.strength > existing.strength) {
                                networkMap.set(network.ssid, network);
                            }
                        }
                        // If existing is active and new is not, keep existing
                    }
                }

                const networks = Array.from(networkMap.values());

                const rNetworks = root.networks;

                const destroyed = rNetworks.filter(rn => !networks.find(n => n.frequency === rn.frequency && n.ssid === rn.ssid && n.bssid === rn.bssid));
                for (const network of destroyed)
                    rNetworks.splice(rNetworks.indexOf(network), 1).forEach(n => n.destroy());

                for (const network of networks) {
                    const match = rNetworks.find(n => n.frequency === network.frequency && n.ssid === network.ssid && n.bssid === network.bssid);
                    if (match) {
                        match.lastIpcObject = network;
                    } else {
                        rNetworks.push(apComp.createObject(root, {
                            lastIpcObject: network
                        }));
                    }
                }
            }
        }
    }

    component AccessPoint: QtObject {
        required property var lastIpcObject
        readonly property string ssid: lastIpcObject.ssid
        readonly property string bssid: lastIpcObject.bssid
        readonly property int strength: lastIpcObject.strength
        readonly property int frequency: lastIpcObject.frequency
        readonly property bool active: lastIpcObject.active
        readonly property string security: lastIpcObject.security
        readonly property bool isSecure: security.length > 0
    }

    Component {
        id: apComp

        AccessPoint {}
    }
}
