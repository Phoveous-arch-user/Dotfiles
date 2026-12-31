import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import Quickshell.Services.Notifications

ShellRoot {
id: root
// matugen-palette
    SystemClock { id: clock; precision: SystemClock.Minutes }
    property var pal: ({})
    function col(name, fallback) { return pal[name] || fallback }
    FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.pal = JSON.parse(text()) } catch (e) {} }
    }
property bool panelOpen: false
    onPanelOpenChanged: Quickshell.execDetached(["sh", "-c",
        "echo " + (panelOpen ? 1 : 0) + " > /run/user/${UID:-1000}/qs-panel-open"])

    property double lastToggleMs: 0
    property var toast: null
    property bool notifOpen: false
    Timer { id: toastTimer; interval: 5000; onTriggered: root.toast = null }
    NotificationServer {
        id: notifServer
        bodySupported: true
        onNotification: function(n) {
            n.tracked = true
            const urgent = n.urgency === NotificationUrgency.Critical; if (urgent || !root.dndActive) { root.toast = n; if (urgent) toastTimer.stop(); else toastTimer.restart() }
        }
    }
Process {
    id: panelStateInit
    running: true
    command: ["sh", "-c", "cat /run/user/${UID:-1000}/qs-panel-open 2>/dev/null || echo 0"]
    stdout: SplitParser {
        onRead: function(line) {
            const v = line.trim()
            if (v === "0") root.panelOpen = false
            else if (v === "1") root.panelOpen = true
        }
    }
}
Process {
    id: panelStateWatch
    running: true
    command: ["sh", "-c", "dir=/run/user/${UID:-1000}; file=qs-panel-open; mkdir -p \"$dir\"; [ -f \"$dir/$file\" ] || echo 0 > \"$dir/$file\"; if command -v inotifywait >/dev/null 2>&1; then while true; do inotifywait -qq -e close_write,moved_to,create \"$dir\" 2>/dev/null; cat \"$dir/$file\" 2>/dev/null; done; else while sleep 0.25; do cat \"$dir/$file\" 2>/dev/null; done; fi"]
    stdout: SplitParser {
        onRead: function(line) {
            const v = line.trim()
            if (v === "0") root.panelOpen = false
            else if (v === "1") root.panelOpen = true
        }
    }
}
property bool wifiActive: true
property bool nightLightActive: false
property bool btActive: false
property bool dndActive: false
property bool vlcRunning: false
property int volumePct: 41
    property double lastVolSetMs: 0
    property double lastSeekSnapMs: 0
property bool audioMuted: false
property real mediaProgress: 0.0
    property real mediaLengthSec: 0
    property real mediaPosSec: 0
    property bool mediaPlaying: false
    property string mediaStatus: "Stopped"
    property string mediaElapsed: "0:00"
    property string mediaRemaining: "-0:00"
    property int notifCount: 0
    property string notifSummary: "No notifications"
    property bool appsDrawerOpen: false
    property bool netBtOpen: false
    property bool switchMenuOpen: false
    Connections { target: root; function onPanelOpenChanged() { if (!root.panelOpen) root.switchMenuOpen = false } }
    property int netBtTab: 0
    property var netBtActiveCard: {
        try {
            const raw = JSON.parse(root.netBtJson || "{}")
            return {
                wifi: {
                    enabled: raw.wifiEnabled !== undefined ? !!raw.wifiEnabled : root.wifiActive,
                    title: "Wi-Fi",
                    activeName: (raw.activeWifi && (raw.activeWifi.ssid || raw.activeWifi.name)) || "Disconnected",
                    activeMeta: (raw.activeWifi && (raw.activeWifi.meta || raw.activeWifi.signal || "Connected")) || "",
                    actionLabel: "Disconnect",
                    listLabel: "OTHER NETWORKS",
                    items: (raw.wifiList || []).map(x => ({
                        name: typeof x === "string" ? x : (x.ssid || x.name || ""),
                        action: "Connect"
                    })),
                    footerLabel: "Scan for networks",
                    footerAction: "scan-wifi"
                },
                bluetooth: {
                    enabled: raw.btEnabled !== undefined ? !!raw.btEnabled : false,
                    title: "Bluetooth",
                    activeName: (raw.activeBt && (raw.activeBt.name || raw.activeBt.alias)) || "Disconnected",
                    activeMeta: (raw.activeBt && (raw.activeBt.meta || "Connected")) || "",
                    actionLabel: "Disconnect",
                    listLabel: "PAIRED DEVICES",
                    items: (raw.btList || []).map(x => ({
                        name: typeof x === "string" ? x : (x.name || x.alias || ""),
                        action: "Connect"
                    })),
                    footerLabel: "Pair a new device",
                    footerAction: "scan-bt"
                }
            }
        } catch (e) {
            return {}
        }
    }
    property string netBtJson: '{"wifiEnabled":true,"activeWifi":null,"wifiList":[],"btEnabled":false,"activeBt":null,"btList":[]}'
    function openNetBt(tab) {
        if (netBtOpen && netBtTab === tab) { netBtOpen = false; return }
        netBtTab = tab
        netBtOpen = true
        runNetBt("json", "")
    }
    // upgrade-bar
    function setVolume(p) {
        volumePct = Math.max(0, Math.min(100, p))
        lastVolSetMs = Date.now()
        Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", (volumePct / 100).toFixed(2)])
    }
    Process {
        id: volProc
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: SplitParser {
            onRead: function(line) {
                root.audioMuted = line.indexOf("MUTED") !== -1
                const v = Math.round(parseFloat(line.split(" ")[1]) * 100)
                if (!isNaN(v) && Date.now() - root.lastVolSetMs > 1200) root.volumePct = Math.min(100, v)
            }
        }
    }
    Timer { interval: 700; running: true; repeat: true; onTriggered: volProc.running = true }
    function runNetBt(action, arg) {
        if (action === "toggle-wifi" || action === "toggle-bt") {   // flip the switch instantly
            const s = JSON.parse(netBtJson)
            const k = action === "toggle-wifi" ? "wifiEnabled" : "btEnabled"
            s[k] = !s[k]
            netBtJson = JSON.stringify(s)
        }
        netBtProc.command = arg
            ? [Quickshell.env("HOME") + "/.config/quickshell/scripts/qs-net-bt.sh", action, arg]
            : [Quickshell.env("HOME") + "/.config/quickshell/scripts/qs-net-bt.sh", action]
        netBtProc.running = false
        netBtProc.running = true
    }
    Process {
        id: netBtProc
       running: true
        command: [Quickshell.env("HOME") + "/.config/quickshell/scripts/qs-net-bt.sh", "json"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim()
                if (t.startsWith("{")) root.netBtJson = t
            }
        }
    }
    property string activeAppsJson: "[]"
    property int activeWindowCount: 0
Process {
    id: hyprClientsProc
    command: ["sh", "-c", "hyprctl clients -j 2>/dev/null | jq -c '{count: length, apps: [.[].class]}' 2>/dev/null || echo '{\"count\":0,\"apps\":[]}'"]
    stdout: SplitParser {
        onRead: data => {
            try {
                const obj = JSON.parse(data.trim())
                if (typeof obj.count === "number") root.activeWindowCount = obj.count
                if (Array.isArray(obj.apps)) root.activeAppsJson = JSON.stringify(obj.apps)
            } catch (e) {}
        }
    }
}
Timer {
    interval: 2000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: hyprClientsProc.running = true
}
property string mediaTitle: "Nothing playing"
    
    property string mediaSource: "generic"
    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: mediaSourceProc.running = true
    }
    Process {
        id: mediaSourceProc
        command: ["sh", "-c", "cat /run/user/${UID:-1000}/qs-media-source 2>/dev/null || echo generic"]
        stdout: SplitParser {
            onRead: function(line) {
                const s = line.trim()
                if (s.length > 0) root.mediaSource = s
            }
        }
    }

readonly property color panelBg: Qt.alpha(col("surface", "#181620"), 0.86)
readonly property color cardBg: Qt.alpha(col("surface_container_high", "#242130"), 0.75)
readonly property color cardBorder: Qt.alpha(col("outline", "#8f8a9e"), 0.25)
readonly property color sliderFill: col("secondary_container", "#524a6b")
readonly property color activeBg: col("primary", "#ebe7f5")
readonly property color activeFg: col("on_primary", "#181620")
readonly property color activeSub: Qt.alpha(activeFg, 0.7)
readonly property color textPrimary: col("on_surface", "#ebe7f5")
readonly property color textMuted: col("on_surface_variant", "#a6a0b8")
    Loader {
        id: matugenColors
        source: Qt.resolvedUrl("overview/common/Appearance.colors.qml")
    }

    readonly property color barAmber: col("primary", "#ffb689")
    readonly property color barAmberDim: col("primary_container", "#e0782a")
    readonly property color barSurface: col("surface_container", "#271d18")
    readonly property color barOutline: col("outline", "#a48c7e")
    readonly property color barFg: col("on_surface", "#f2dfd5")
    property int cpuPct: 0
    property int ramPct: 0
    property int activeWorkspace: 1
    property var workspaceIds: [1]
    property string activeWindowTitle: "kitty: shell"

    Process {
        id: sysStatsProc
        command: ["sh", "-c", "read _ a b c d e f g h _ < /proc/stat; sleep 1; read _ i j k l m n o p _ < /proc/stat; t=$((i+j+k+l+m+n+o+p-a-b-c-d-e-f-g-h)); idle=$((l+m-d-e)); r=$(awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{printf \"%d\",(t-a)*100/t}' /proc/meminfo); echo \"$((t>0 ? 100*(t-idle)/t : 0))|$r\""]
        stdout: SplitParser {
            onRead: function(line) {
                const parts = line.trim().split("|")
                if (parts.length >= 2) {
                    const c = parseInt(parts[0], 10)
                    const r = parseInt(parts[1], 10)
                    if (!isNaN(c)) root.cpuPct = Math.max(0, Math.min(100, c))
                    if (!isNaN(r)) root.ramPct = Math.max(0, Math.min(100, r))
                }
            }
        }
        onExited: function(code, status) {
            if (code !== 0) console.warn("sysStatsProc exited:", code, status)
        }
    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: sysStatsProc.running = true
    }

    Process {
        id: hyprStateProc
        command: [Quickshell.env("HOME") + "/.config/quickshell/scripts/qs-hypr-watch.sh"]
        stdout: SplitParser {
            onRead: function(line) {
                const parts = line.trim().split("|")
                const ws = parseInt((parts[0] || "1").trim(), 10)
                if (!isNaN(ws)) root.activeWorkspace = ws
                const rawIds = (parts[2] || "").split(",").map(s => parseInt(s.trim(), 10)).filter(n => !isNaN(n))
                if (rawIds.length > 0) root.workspaceIds = rawIds
                const title = parts.slice(1, rawIds.length ? -1 : undefined).join("|").trim()
                root.activeWindowTitle = title === "null" ? "" : title
            }
        }
        onExited: function(code, status) {
            if (code !== 0) console.warn("hyprStateProc exited:", code, status)
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!hyprStateProc.running) hyprStateProc.running = true
    }



    function fmtTime(sec) {
        if (!isFinite(sec) || sec < 0) return "0:00";
        var total = Math.floor(sec);
        var m = Math.floor(total / 60);
        var r = total % 60;
        return m + ":" + (r < 10 ? "0" : "") + r;
    }

Process { id: runCmd }
function execAsync(cmd) { Quickshell.execDetached(cmd) }

Timer {
    interval: 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: pollState.running = true
}

Timer {
   id: mediaTick
   interval: 1000
   repeat: true
   running: root.mediaPlaying && root.mediaLengthSec > 0
   property double lastTickMs: 0
   onRunningChanged: {
       if (running) {
           lastTickMs = Date.now()
       } else if (root.mediaLengthSec > 0) {
           lastTickMs = 0
           pollState.running = true
       }
   }
   onTriggered: {
       var now = Date.now()
       var dt = lastTickMs > 0 ? Math.min(2.0, Math.max(0.25, (now - lastTickMs) / 1000.0)) : 1.0
       lastTickMs = now
       root.mediaPosSec = Math.min(root.mediaLengthSec, root.mediaPosSec + dt)
       root.mediaProgress = root.mediaPosSec / root.mediaLengthSec
       root.mediaElapsed = root.fmtTime(Math.floor(root.mediaPosSec))
       root.mediaRemaining = "-" + root.fmtTime(Math.max(0, Math.ceil(root.mediaLengthSec - root.mediaPosSec)))
   }
}

Process {
   id: pollState
   command: ["sh", Quickshell.env("HOME") + "/.config/quickshell/poll-state.sh"]
   stdout: SplitParser {
       onRead: function(l) {
            const parts = l.trim().split("|")
            if (parts.length < 5) return
            if (Date.now() - root.lastToggleMs > 3000) {
                wifiActive = parts[0] === "enabled"
                btActive = parts[1] === "1"
            }
            vlcRunning = parts[3] === "1"
            const v = parseInt(parts[4], 10)
            if (!isNaN(v) && (Date.now() - root.lastVolSetMs) > 1200) volumePct = Math.max(0, Math.min(100, v))

            const titleNow = (parts[5] && parts[5].length > 0) ? parts[5] : root.mediaTitle
            const trackChanged = titleNow !== root.mediaTitle
            if (trackChanged) {
                root.mediaTitle = titleNow
                root.mediaPosSec = 0
            }

            if (parts.length > 6) {
                root.mediaStatus = parts[6]
                root.mediaPlaying = (parts[6] === "Playing")
            if (parts.length > 7) { const n = parseInt(parts[7], 10); if (!isNaN(n)) root.notifCount = n }
            }
               if (parts.length > 10) {
                const rawPos = parseFloat(parts[9])
                const rawLen = parseFloat(parts[10])
                const validLen = isFinite(rawLen) && rawLen > 0
                if (validLen) {
                    root.mediaLengthSec = rawLen
                }

                if (root.mediaStatus === "Stopped" && !validLen) {
                    root.mediaLengthSec = 0
                    root.mediaPosSec = 0
                    root.mediaProgress = 0.0
                    root.mediaElapsed = "0:00"
                    root.mediaRemaining = "-0:00"
                } else if (validLen && isFinite(rawPos) && rawPos >= 0) {
                    const looksLikeBogusZero = !trackChanged && root.mediaPlaying && rawPos < 0.25 && !validLen && root.mediaPosSec > 5.0
                    if (!looksLikeBogusZero) {
                        const expectedPos = root.mediaPlaying ? Math.min(root.mediaLengthSec, rawPos + 0.55) : rawPos
                        const diff = expectedPos - root.mediaPosSec
                        if (trackChanged || !root.mediaPlaying || Math.abs(diff) > 1.5 || root.mediaPosSec === 0) {
                            root.lastSeekSnapMs = Date.now()
                            root.mediaPosSec = expectedPos
                        } else {
                            root.mediaPosSec = Math.max(0, Math.min(root.mediaLengthSec, root.mediaPosSec + diff * 0.6))
                        }
                        root.mediaProgress = root.mediaPosSec / root.mediaLengthSec
                        root.mediaElapsed = root.fmtTime(Math.floor(root.mediaPosSec))
                        root.mediaRemaining = "-" + root.fmtTime(Math.max(0, Math.ceil(root.mediaLengthSec - root.mediaPosSec)))
                        if (typeof mediaTick !== "undefined") mediaTick.lastTickMs = Date.now()
                    }
                }
            }
               }
           }
       }

PanelWindow {
    id: topBarWin
    property bool volHover: false
    WlrLayershell.keyboardFocus: volHover ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    

    property string _pendingCmd: ""
    Process {
        id: ws1Proc
        command: ["hyprctl", "dispatch", "workspace", "1"]
    }
    Process {
        id: ws2Proc
        command: ["hyprctl", "dispatch", "workspace", "2"]
    }
    Process {
        id: muteProc
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
    }
    anchors { top: true; left: true; right: true }
    margins { top: 8; left: 14; right: 14 }
    implicitHeight: 36
    color: "transparent"
    exclusionMode: ExclusionMode.Auto

    property color pillBg: Qt.rgba(root.barSurface.r, root.barSurface.g, root.barSurface.b, 0.82)
    property color pillBorder: Qt.rgba(root.barOutline.r, root.barOutline.g, root.barOutline.b, 0.34)
    property color pillText: Qt.rgba(root.barFg.r, root.barFg.g, root.barFg.b, 0.94)

                                            Item {
                                                                Layout.preferredWidth: trayRow.implicitWidth
                                                                Layout.preferredHeight: 20
                                                                visible: false

                                                                Row {
                                                                    id: trayRow
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    spacing: 6

                                                                    Repeater {
                                                                        model: SystemTray.items

                                                                        delegate: Item {
                                                                            required property var modelData
                                                                            width: 18
                                                                            height: 18

                                                                            IconImage {
                                                                                anchors.fill: parent
                                                                                source: modelData.icon
                                                                                visible: status !== Image.Error
                                                                                mipmap: true
                                                                            }

                                                                            // QsMenuAnchor disabled for artifact test

                                                                            MouseArea {
                                                                                anchors.fill: parent
                                                                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                                                                hoverEnabled: true
                                                                                onClicked: (mouse) => {
                                                                                    if (mouse.button === Qt.RightButton) {
                                                                                        /* menu test */
                                                                                    } else {
                                                                                        modelData.activate()
                                                                                    }
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }

                    Item {
        anchors.fill: parent

        // Left pill
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: 32
            radius: 16
            color: topBarWin.pillBg
            border.width: 1
            border.color: topBarWin.pillBorder
            implicitWidth: leftRow.implicitWidth + 24

            RowLayout {
                id: leftRow
                anchors.centerIn: parent
                spacing: 9

                Text {
                text: "󰣇"
                color: topBarWin.pillText
                font.pixelSize: 13
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.execAsync(["sh", "-c", "pgrep -x walker >/dev/null && pkill -x walker || setsid -f walker >/dev/null 2>&1"])
                }
            }

                Row {
                id: wsPills
                spacing: 5
                Layout.alignment: Qt.AlignVCenter

                Repeater {
                    model: {
                        const base = root.workspaceIds && root.workspaceIds.length ? root.workspaceIds.slice() : [1]
                        if (base.indexOf(root.activeWorkspace) === -1) base.push(root.activeWorkspace)
                        base.sort((a, b) => a - b)
                        return base
                    }

                    delegate: Rectangle {
                        required property int modelData
                        readonly property bool isActive: modelData === root.activeWorkspace
                        width: isActive ? 18 : 6
                        height: 6
                        radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: isActive ? root.barAmber : Qt.alpha(root.barFg, 0.35)

                    }
                }
            }


                Text {
                    text: root.activeWindowTitle.split(":")[0].trim()
                    visible: text.length > 0
                    Layout.preferredWidth: Math.min(implicitWidth, 150)
                    color: topBarWin.pillText
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    Layout.maximumWidth: 150
                }
            }
        }

        // Center pill: Date & time
        Rectangle {
            anchors.centerIn: parent

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.execAsync(["sh", "-c", "command -v gnome-clocks >/dev/null && exec setsid -f gnome-clocks >/dev/null 2>&1 || setsid -f kclock >/dev/null 2>&1"])
            }
            height: 32
            radius: 16
            color: topBarWin.pillBg
            border.width: 1
            border.color: topBarWin.pillBorder
            implicitWidth: clockRow.implicitWidth + 34

            RowLayout {
                id: clockRow
                anchors.centerIn: parent
                spacing: 12
                Text { text: Qt.formatDateTime(clock.date, "ddd d MMM"); color: topBarWin.pillText; font.pixelSize: 12 }
                Text { text: Qt.formatDateTime(clock.date, "HH:mm"); color: topBarWin.pillText; font.pixelSize: 12; font.bold: true }
            }
        }

        // Right pill: VOL / CPU / RAM + icons
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 32
            radius: 16
            color: topBarWin.pillBg
            border.width: 1
            border.color: topBarWin.pillBorder
            implicitWidth: rightRow.implicitWidth + 24

            RowLayout {
                id: rightRow
                anchors.centerIn: parent
                spacing: 11

                Item {
                    implicitWidth: volRow.implicitWidth
                    implicitHeight: 24
                    focus: true
                    Keys.onUpPressed: root.setVolume(root.volumePct + 5)
                    Keys.onDownPressed: root.setVolume(root.volumePct - 5)
                    RowLayout {
                        id: volRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text { text: "VOL"; color: root.textMuted; font.pixelSize: 9; font.family: "monospace" }
                        Text { text: root.audioMuted ? "MUTE" : String(root.volumePct); color: topBarWin.pillText; font.pixelSize: 11; font.family: "monospace" }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: { topBarWin.volHover = true; parent.forceActiveFocus() }
                        onExited: topBarWin.volHover = false
                        onClicked: { root.audioMuted = !root.audioMuted; muteProc.running = true }
                        onWheel: function(w) { root.setVolume(root.volumePct + (w.angleDelta.y > 0 ? 5 : -5)) }
                    }
                }

                RowLayout {
                    spacing: 4
                    Text { text: "CPU"; color: root.textMuted; font.pixelSize: 9; font.family: "monospace" }
                    Text { text: String(root.cpuPct); color: topBarWin.pillText; font.pixelSize: 11; font.family: "monospace" }
                }

                RowLayout {
                    spacing: 4
                    Text { text: "RAM"; color: root.textMuted; font.pixelSize: 9; font.family: "monospace" }
                    Text { text: String(root.ramPct); color: topBarWin.pillText; font.pixelSize: 11; font.family: "monospace" }
                }

                Text {
                    text: root.wifiActive ? "󰤨" : "󰤭"
                    color: topBarWin.pillText
                    font.pixelSize: 13
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openNetBt(0)
                    }
                }
                Text {
                    text: root.btActive ? "󰂯" : "󰂲"
                    color: topBarWin.pillText
                    font.pixelSize: 13
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openNetBt(1)
                    }
                }

                Text {
                    text: root.dndActive ? "󰂛" : "󰂚"
                    color: topBarWin.pillText
                    font.pixelSize: 13
                    MouseArea { anchors.fill: parent; onClicked: root.panelOpen = !root.panelOpen }
                }

                Text {
                    text: "󰐥"
                    color: topBarWin.pillText
                    font.pixelSize: 13
                    MouseArea { anchors.fill: parent; onClicked: root.execAsync([Quickshell.env("HOME") + "/.config/hypr/scripts/power-menu.sh"]) }
                }
            }
        }
PanelWindow {
    id: panelWin
    onVisibleChanged: if (!visible) root.notifOpen = false
    visible: root.panelOpen
    anchors { top: true; bottom: true; right: true }
    margins { top: 44; bottom: 0; right: 0 }
    implicitWidth: 340
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    Rectangle {
        anchors.fill: parent
        topLeftRadius: 24
        bottomLeftRadius: 24
        color: root.panelBg
        border.width: 1
        border.color: root.cardBorder

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            visible: root.notifOpen
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                Text { text: "Notifications"; color: root.textPrimary; font.pixelSize: 17; font.weight: Font.Medium; Layout.fillWidth: true }
                Text {
                    text: "Clear all"
                    visible: notifList.count > 0
                    color: root.textMuted
                    font.pixelSize: 12
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: notifServer.trackedNotifications.values.slice().forEach(n => n.dismiss()) }
                }
                Text {
                    text: "‹ Back"
                    color: root.textMuted
                    font.pixelSize: 12
                    MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: root.notifOpen = false }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Text {
                    anchors.centerIn: parent
                    visible: notifList.count === 0
                    text: "Nothing new"
                    color: root.textMuted
                    font.pixelSize: 13
                }

                ListView {
                    id: notifList
                    anchors.fill: parent
                    clip: true
                    spacing: 8
                    boundsBehavior: Flickable.StopAtBounds
                    model: notifServer.trackedNotifications

                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        width: ListView.view.width
                        height: info.implicitHeight + 20
                        radius: 16
                        color: root.cardBg

                        ColumnLayout {
                            id: info
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10; leftMargin: 14; rightMargin: 34 }
                            spacing: 2
                            Text { text: card.modelData.appName; textFormat: Text.PlainText; color: root.textMuted; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideRight }
                            Text { text: card.modelData.summary; textFormat: Text.PlainText; color: root.textPrimary; font.pixelSize: 13; font.weight: Font.Medium; Layout.fillWidth: true; elide: Text.ElideRight }
                            Text { text: card.modelData.body; visible: text !== ""; textFormat: Text.PlainText; color: root.textMuted; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight }
                        }

                        Text {
                            anchors { right: parent.right; top: parent.top; margins: 12 }
                            text: "✕"
                            color: root.textMuted
                            font.pixelSize: 12
                            MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: card.modelData.dismiss() }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            visible: !root.notifOpen
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            anchors.topMargin: 20
            anchors.bottomMargin: 18
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { text: Qt.formatDateTime(clock.date, "HH:mm"); color: root.textPrimary; font.pixelSize: 34; font.weight: Font.Medium }
                Text { text: Qt.formatDateTime(clock.date, "ddd, d MMM"); color: root.textMuted; font.pixelSize: 14; Layout.alignment: Qt.AlignBaseline }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 184
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 20
                        color: root.wifiActive ? root.activeBg : root.cardBg
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12; spacing: 10
                            Text { text: "󰤨"; font.pixelSize: 20; color: root.wifiActive ? root.activeFg : root.textPrimary }
                            ColumnLayout {
                                spacing: 1
                                Text { text: "Wi-Fi"; font.pixelSize: 15; font.weight: Font.Medium; color: root.wifiActive ? root.activeFg : root.textPrimary }
                                Text { text: root.wifiActive ? "On" : "Off"; font.pixelSize: 12; color: root.wifiActive ? root.activeSub : root.textMuted }
                            }
                        }
                        MouseArea { anchors.fill: parent; onClicked: { root.lastToggleMs = Date.now(); root.wifiActive = !root.wifiActive; root.execAsync(["nmcli","radio","wifi",root.wifiActive?"on":"off"]) } }
                    }

                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 20
                        color: root.nightLightActive ? root.activeBg : root.cardBg
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12; spacing: 10
                            Text { text: "󰖔"; font.pixelSize: 20; color: root.nightLightActive ? root.activeFg : root.textPrimary }
                            ColumnLayout {
                                spacing: 1
                                Text { text: "Night Light"; font.pixelSize: 14; font.weight: Font.Medium; color: root.nightLightActive ? root.activeFg : root.textPrimary }
                                Text { text: root.nightLightActive ? "On" : "Off"; font.pixelSize: 12; color: root.nightLightActive ? root.activeSub : root.textMuted }
                            }
                        }
                        MouseArea { anchors.fill: parent; onClicked: { root.nightLightActive = !root.nightLightActive; root.execAsync(["sh","-c","~/.config/hypr/scripts/blue-light.sh toggle"]) } }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 128; Layout.fillHeight: true; radius: 20
                    color: root.btActive ? root.activeBg : root.cardBg
                    ColumnLayout {
                        anchors.centerIn: parent; spacing: 6
                        Text { Layout.alignment: Qt.AlignHCenter; text: "󰂯"; font.pixelSize: 26; color: root.btActive ? root.activeFg : root.textPrimary }
                        Text { Layout.alignment: Qt.AlignHCenter; text: "Bluetooth"; font.pixelSize: 15; font.weight: Font.Medium; color: root.btActive ? root.activeFg : root.textPrimary }
                        Text { Layout.alignment: Qt.AlignHCenter; text: root.btActive ? "On" : "Off"; font.pixelSize: 12; color: root.btActive ? root.activeSub : root.textMuted }
                    }
                    MouseArea { anchors.fill: parent; onClicked: { root.lastToggleMs = Date.now(); root.btActive = !root.btActive; root.execAsync(["sh","-c", root.btActive ? "rfkill unblock bluetooth; bluetoothctl power on" : "bluetoothctl power off"]) } }
                }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: 10
               Rectangle {
                   Layout.fillWidth: true; Layout.preferredHeight: 46; radius: 23; color: root.cardBg; clip: true
                   Rectangle { anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; width: Math.max(parent.height, parent.width * (root.volumePct / 100)); radius: 23; color: root.sliderFill }
                   RowLayout {
                       anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 10
                       Text { text: root.volumePct === 0 ? "󰖁" : "󰕾"; color: root.textPrimary; font.pixelSize: 17 }
                       Text { text: root.volumePct + "%"; color: root.textPrimary; font.pixelSize: 14; font.weight: Font.Medium }
                       Item { Layout.fillWidth: true }
                   }
                   MouseArea {
                       anchors.fill: parent
                       hoverEnabled: true
                       onClicked: function(m) {
                           const p = Math.max(0, Math.min(100, Math.round((m.x / width) * 100)));
                           root.volumePct = p;
                           root.lastVolSetMs = Date.now();
                           root.execAsync(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", (p / 100).toFixed(2)]);
                       }
                       onWheel: function(w) {
                           const step = w.angleDelta.y > 0 ? 2 : -2;
                           const p = Math.max(0, Math.min(100, root.volumePct + step));
                           root.volumePct = p;
                           root.lastVolSetMs = Date.now();
                           root.execAsync(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", (p / 100).toFixed(2)]);
                       }
                   }
               }
               Rectangle {
                   width: 46; height: 46; radius: 23; color: root.cardBg
                   Rectangle { anchors.centerIn: parent; width: 9; height: 9; radius: 5; color: root.textPrimary }
                   MouseArea { anchors.fill: parent; onClicked: root.execAsync(["sh","-c","command -v pavucontrol >/dev/null && exec pavucontrol || exec wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"]) }
               }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Item { Layout.fillWidth: true }
                Rectangle {
                    width: 58; height: 58; radius: 29
                    color: root.dndActive ? root.activeBg : root.cardBg
                    Text { anchors.centerIn: parent; text: "󰂛"; font.pixelSize: 21; color: root.dndActive ? root.activeFg : root.textPrimary }
                    MouseArea { anchors.fill: parent; onClicked: { root.dndActive = !root.dndActive; if (root.dndActive) root.toast = null } }
                }
                Rectangle {
                    width: 58; height: 58; radius: 29; color: root.cardBg
                    Text { anchors.centerIn: parent; text: "󰅌"; font.pixelSize: 20; color: root.textPrimary }
                    MouseArea { anchors.fill: parent; onClicked: { root.panelOpen = false; root.execAsync(["sh","-c","~/.local/bin/cliphist-wofi"]) } }
                }
                Rectangle {
                    width: 58; height: 58; radius: 29; color: root.cardBg
                    Text { anchors.centerIn: parent; text: "󰇰"; font.pixelSize: 21; color: root.textPrimary }
                    MouseArea { anchors.fill: parent; onClicked: { root.panelOpen = false; root.execAsync(["sh","-c","(command -v zen-browser >/dev/null 2>&1 && exec zen-browser https://mail.proton.me/u/1/inbox#category=primary || exec zen https://mail.proton.me/u/1/inbox#category=primary)"]) } }
                }
                Rectangle {
                    width: 58; height: 58; radius: 29
                    color: root.vlcRunning ? root.activeBg : root.cardBg
                    Text { anchors.centerIn: parent; text: "󰕼"; font.pixelSize: 21; color: root.vlcRunning ? root.activeFg : root.textPrimary }
                    MouseArea { anchors.fill: parent; onClicked: root.execAsync(["sh","-c","pgrep -x vlc >/dev/null && pkill -x vlc || vlc"]) }
                }
                Item { Layout.fillWidth: true }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 96; radius: 20; color: root.cardBg
                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 14; spacing: 12
                    RowLayout {
                        Layout.fillWidth: true; spacing: 12
                        Rectangle {
                            width: 38; height: 38; radius: 10; color: root.sliderFill; clip: true
                            Image {
                                id: sourceIcon
                                anchors.fill: parent
                                anchors.margins: 5
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                                sourceSize: Qt.size(56, 56)
                                opacity: root.mediaSource === "whatsapp" ? 0.65 : 1.0
                                source: root.mediaSource !== "generic"
                                    ? Qt.resolvedUrl("media-icons/" + root.mediaSource + ".png")
                                    : ""
                                visible: status === Image.Ready
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "󰎈"
                                color: root.textPrimary
                                font.pixelSize: 18
                                visible: sourceIcon.status !== Image.Ready
                            }
                        }
                        Text { text: root.mediaTitle; color: root.textPrimary; font.pixelSize: 15; font.weight: Font.Medium; Layout.fillWidth: true; elide: Text.ElideRight }
                        RowLayout {
                            spacing: 12
                            Text { text: "󰒮"; color: root.textPrimary; font.pixelSize: 17; MouseArea { anchors.fill: parent; onClicked: root.execAsync(["playerctl","previous"]) } }
                            Text { text: root.mediaPlaying ? "󰏤" : "󰐊"; color: root.textPrimary; font.pixelSize: 17; MouseArea { anchors.fill: parent; onClicked: root.execAsync(["playerctl","play-pause"]) } }
                            Text { text: "󰒭"; color: root.textPrimary; font.pixelSize: 17; MouseArea { anchors.fill: parent; onClicked: root.execAsync(["playerctl","next"]) } }
                        }
                    }
RowLayout { Layout.fillWidth: true; spacing: 8; Text { text: root.mediaElapsed; color: root.textMuted; font.pixelSize: 11 } Rectangle { Layout.fillWidth: true; height: 14; radius: 7; color: "transparent"; Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 3; radius: 1.5; color: root.sliderFill; Rectangle { width: parent.width * root.mediaProgress; height: parent.height; radius: 1.5; color: root.textPrimary } } MouseArea { anchors.fill: parent; onClicked: function(m) { var r = Math.max(0, Math.min(1, m.x / width)); root.mediaProgress = r; root.mediaPosSec = root.mediaLengthSec * r; root.mediaElapsed = root.fmtTime(root.mediaPosSec); root.mediaRemaining = "-" + root.fmtTime(Math.max(0, root.mediaLengthSec - root.mediaPosSec)); var cmd = "len=$(playerctl metadata mpris:length 2>/dev/null); [ -n \"$len\" ] && [ \"$len\" -gt 0 ] && playerctl position $(awk -v l=\"$len\" -v r=" + r + " 'BEGIN{printf \"%.2f\", (l/1000000)*r}') 2>/dev/null || true"; root.execAsync(["sh","-c",cmd]); } } } Text { text: root.mediaRemaining; color: root.textMuted; font.pixelSize: 11 } }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                radius: 22
                color: root.notifOpen ? root.activeBg : root.cardBg
                Text {
                    anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                    text: "Notifications (" + notifServer.trackedNotifications.values.length + ")"
                    color: root.notifOpen ? root.activeFg : root.textPrimary
                    font.pixelSize: 13
                }
                Text {
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    text: root.notifOpen ? "›" : "‹"
                    color: root.notifOpen ? root.activeFg : root.textMuted
                    font.pixelSize: 18
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.notifOpen = !root.notifOpen }
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 42; radius: 21; color: root.cardBg
                    RowLayout { anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; Text { text: "󰕰  " + root.activeWindowCount + (root.activeWindowCount === 1 ? " app is active" : " apps are active"); color: root.textPrimary; font.pixelSize: 13 } Item { Layout.fillWidth: true } Text { text: "›"; color: root.textMuted; font.pixelSize: 18 } } MouseArea { anchors.fill: parent; onClicked: root.appsDrawerOpen = !root.appsDrawerOpen }
                }
                Rectangle { width: 42; height: 42; radius: 21; color: root.cardBg; Text { anchors.centerIn: parent; text: "󰏘"; color: root.textPrimary; font.pixelSize: 17 } MouseArea { anchors.fill: parent; onClicked: { root.switchMenuOpen = !root.switchMenuOpen } } }
                Rectangle { width: 42; height: 42; radius: 21; color: root.cardBg; Text { anchors.centerIn: parent; text: "󰐥"; color: root.textPrimary; font.pixelSize: 17 } MouseArea { anchors.fill: parent; onClicked: { root.panelOpen = false; root.execAsync([Quickshell.env("HOME") + "/.config/hypr/scripts/power-menu.sh"]) } } }
            }
        }
    }
}
}
}

PanelWindow {
    visible: root.toast !== null && !root.panelOpen
    anchors { top: true; right: true }
    margins { top: 48; right: 14 }
    implicitWidth: 320
    implicitHeight: toastText.implicitHeight + 24
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: root.panelBg
        border.width: 1
        border.color: root.cardBorder
        ColumnLayout {
            id: toastText
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            Text { text: root.toast ? root.toast.summary : ""; textFormat: Text.PlainText; color: root.textPrimary; font.pixelSize: 13; font.weight: Font.Medium; Layout.fillWidth: true; elide: Text.ElideRight }
            Text { text: root.toast ? root.toast.body : ""; textFormat: Text.PlainText; color: root.textMuted; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
        }
        MouseArea { anchors.fill: parent; onClicked: root.toast = null }
    }
}

// Switcher menu (theme / wallpaper / login screen)
PanelWindow {
    id: switchWin
    visible: root.switchMenuOpen && root.panelOpen
    focusable: true
    anchors { bottom: true; right: true }
    margins { bottom: 68; right: 70 }
    implicitWidth: 210
    implicitHeight: switchColumn.implicitHeight + 16
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    HyprlandFocusGrab {
        windows: [switchWin, panelWin]
        active: switchWin.visible
        onCleared: root.switchMenuOpen = false
    }

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: root.panelBg
        border.width: 1
        border.color: root.cardBorder
        focus: true
        Keys.onEscapePressed: root.switchMenuOpen = false

        ColumnLayout {
            id: switchColumn
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            spacing: 6

            Repeater {
                model: [
                    { label: "Theme", cmd: ["sh", "-c", "~/.config/hypr/scripts/theme-switcher.sh"] },
                    { label: "Wallpaper", cmd: ["sh", "-c", "~/.config/hypr/scripts/wallpaper-picker.sh"] },
                    { label: "Login screen", cmd: ["sh", "-c", "~/.config/hypr/scripts/sddm-picker.sh"] }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 14
                    color: hover.containsMouse ? root.activeBg : root.cardBg

                    Text {
                        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        text: modelData.label
                        color: hover.containsMouse ? root.activeFg : root.textPrimary
                        font.pixelSize: 13
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const cmd = modelData.cmd
                            root.switchMenuOpen = false
                            root.panelOpen = false
                            Quickshell.execDetached(cmd)
                        }
                    }
                }
            }
        }
    }
}

// Two-tab Wi-Fi / Bluetooth popover card
PanelWindow {
   id: netBtWin
   focusable: true
   HyprlandFocusGrab {
       windows: [netBtWin, topBarWin]
       active: root.netBtOpen
       onCleared: root.netBtOpen = false
   }
   visible: root.netBtOpen
   anchors { top: true; right: true }
   margins { top: 48; right: 14 }
   implicitWidth: 340
   implicitHeight: 430
   color: "transparent"
   exclusionMode: ExclusionMode.Ignore

Rectangle {
    id: netBtCard
    focus: true
    Keys.onEscapePressed: root.netBtOpen = false
    width: 340
    height: 430
    radius: 22
    color: Qt.rgba(root.barSurface.r, root.barSurface.g, root.barSurface.b, 0.94)
    border.width: 1
    border.color: Qt.rgba(root.barOutline.r, root.barOutline.g, root.barOutline.b, 0.45)
    anchors.fill: parent
    readonly property var activeTabData: {
        const d = root.netBtActiveCard || {}
        if (root.netBtTab === 0) {
            return d.wifi || {
                enabled: root.wifiActive,
                title: "Wi-Fi",
                activeName: "Home",
                activeMeta: "Connected",
                actionLabel: "Disconnect",
                listLabel: "OTHER NETWORKS",
                items: [],
                footerLabel: "Scan for networks",
                footerAction: "scan-wifi"
            }
        }
        return d.bluetooth || {
            enabled: true,
            title: "Bluetooth",
            activeName: "Earbuds",
            activeMeta: "Connected",
            actionLabel: "Disconnect",
            listLabel: "PAIRED DEVICES",
            items: [],
            footerLabel: "Pair a new device",
            footerAction: "scan-bt"
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 14

        // Segmented tab switcher: Wi-Fi | Bluetooth
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 19
            color: Qt.rgba(root.barSurface.r, root.barSurface.g, root.barSurface.b, 0.55)

            RowLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 4

                Repeater {
                    model: ["Wi-Fi", "Bluetooth"]
                    delegate: Rectangle {
                        required property string modelData
                        required property int index
                        readonly property bool selected: root.netBtTab === index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 15
                        color: selected ? root.barFg : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            color: selected ? root.barSurface : root.barFg
                            font.pixelSize: 13
                            font.bold: selected
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.netBtTab = index
                                root.runNetBt("json", "")
                            }
                        }
                    }
                }
            }
        }

        // Section header + power toggle
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: netBtCard.activeTabData.title
                color: root.barFg
                font.pixelSize: 16
                font.bold: true
                Layout.fillWidth: true
            }
            Rectangle {
                width: 44
                height: 24
                radius: 12
                color: netBtCard.activeTabData.enabled ? root.barFg : Qt.rgba(root.barOutline.r, root.barOutline.g, root.barOutline.b, 0.35)

                Rectangle {
                    width: 18
                    height: 18
                    radius: 9
                    anchors.verticalCenter: parent.verticalCenter
                    x: netBtCard.activeTabData.enabled ? parent.width - width - 3 : 3
                    color: root.barSurface
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runNetBt(root.netBtTab === 0 ? "toggle-wifi" : "toggle-bt", "")
                }
            }
        }

        // Active connection card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 92
            radius: 18
            color: Qt.rgba(root.barFg.r, root.barFg.g, root.barFg.b, 0.14)

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                Text {
                    text: root.netBtTab === 0 ? "󰤨" : "󰂯"
                    color: root.barFg
                    font.pixelSize: 20
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: netBtCard.activeTabData.activeName || "Disconnected"
                        color: root.barFg
                        font.pixelSize: 15
                        font.bold: true
                    }
                    Text {
                        text: netBtCard.activeTabData.activeMeta || ""
                        color: Qt.rgba(root.barFg.r, root.barFg.g, root.barFg.b, 0.72)
                        font.pixelSize: 12
                    }
                }

                Text {
                    text: netBtCard.activeTabData.actionLabel || "Disconnect"
                    visible: netBtCard.activeTabData.activeName !== "Disconnected"
                    color: root.barFg
                    font.pixelSize: 12
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runNetBt(root.netBtTab === 0 ? "disconnect-wifi" : "disconnect-bt", "")
                    }
                }
            }
        }

        Text {
            text: netBtCard.activeTabData.listLabel || "AVAILABLE"
            color: Qt.rgba(root.barFg.r, root.barFg.g, root.barFg.b, 0.65)
            font.pixelSize: 11
            font.letterSpacing: 1
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: netBtCard.activeTabData.items || []

            delegate: RowLayout {
                required property var modelData
                width: ListView.view.width
                height: 32
                spacing: 10

                Text {
                    text: root.netBtTab === 0 ? "󰤨" : "󰂯"
                    color: root.barFg
                    font.pixelSize: 14
                }
                Text {
                    text: modelData.name || ""
                    color: root.barFg
                    font.pixelSize: 13
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text {
                    text: modelData.action || "Connect"
                    color: Qt.rgba(root.barFg.r, root.barFg.g, root.barFg.b, 0.78)
                    font.pixelSize: 12
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runNetBt(root.netBtTab === 0 ? "connect-wifi" : "connect-bt", modelData.name || "")
                    }
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: netBtCard.activeTabData.footerLabel || "Scan"
            color: Qt.rgba(root.barFg.r, root.barFg.g, root.barFg.b, 0.82)
            font.pixelSize: 12
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.runNetBt(netBtCard.activeTabData.footerAction || "scan", "")
            }
        }
    }
}
}

}
