import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool active: true
    property bool eager: false
    property int eagerInterval: 16
    property int idleInterval: 90
    readonly property string socketPath: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/"
        + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket.sock"
    property real globalX: -1e5
    property real globalY: -1e5
    property real pendingX: 0

    Timer {
        interval: root.eager ? root.eagerInterval : root.idleInterval
        repeat: true
        running: root.active && Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== ""
        triggeredOnStart: true
        onTriggered: if (!query.connected) query.connected = true
    }

    Socket {
        id: query
        path: root.socketPath
        parser: SplitParser {
            onRead: line => {
                const x = /"x":\s*(-?[\d.]+)/.exec(line)
                if (x) root.pendingX = Number(x[1])
                const y = /"y":\s*(-?[\d.]+)/.exec(line)
                if (!y) return
                root.globalX = root.pendingX
                root.globalY = Number(y[1])
                query.connected = false
            }
        }
        onConnectionStateChanged: {
            if (!connected) return
            write("j/cursorpos")
            flush()
        }
        onError: connected = false
    }
}
