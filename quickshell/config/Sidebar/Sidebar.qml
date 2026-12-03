import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../Components" as Components
import "../Theme" as Theme
import "../Services" as Services

Scope {
    id: root

    property bool opened: false
    readonly property real dropRadius: 30
    readonly property real restReach: dropRadius + 22
    readonly property real longestReach: dropRadius + 64
    readonly property real followZone: longestReach + dropRadius + 24
    readonly property real followSlack: dropRadius + 120
    readonly property real edgeStripWidth: 2
    readonly property real topInset: 64
    readonly property real panelWidth: 360
    readonly property real panelMargin: 12
    readonly property real panelRadius: 20
    readonly property bool near: tracker.containsMouse && win.width - tracker.pointerX <= followZone
    readonly property bool dropShown: grow.value > 0.01 || morph.value > 0.01

    function open() {
        if (!opened) Services.MeiTeam.refresh()
        opened = true
    }
    function close() { opened = false }
    function toggle() {
        if (opened) close(); else open()
    }

    IpcHandler {
        target: "sidebar"
        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
        function refresh(): void { Services.MeiTeam.refresh() }
        function state(): string {
            const team = Services.MeiTeam
            return JSON.stringify({
                open: root.opened,
                dropShown: root.dropShown,
                dropY: Math.round(lift.value),
                loading: team.loading,
                checkedAt: team.loaded ? team.checkedAt.toISOString() : null,
                error: team.error,
                workers: team.workers,
                jobs: team.jobs
            })
        }
    }

    Components.Spring {
        id: grow
        to: root.near || root.opened ? 1 : 0
        stiffness: Theme.Motion.liquidStiffness
        damping: Theme.Motion.liquidDamping
    }

    Components.Spring {
        id: reach
        to: root.near && !root.opened
            ? Math.max(root.restReach, Math.min(root.longestReach, win.width - tracker.pointerX))
            : root.restReach
        stiffness: Theme.Motion.liquidStiffness
        damping: 14
    }

    Components.Spring {
        id: lift
        to: Math.max(root.topInset + root.dropRadius, Math.min(win.height - root.dropRadius - root.panelMargin, tracker.pointerY))
        stiffness: Theme.Motion.liquidStiffness
        damping: 16
    }

    Components.Spring {
        id: morph
        to: root.opened ? 1 : 0
        stiffness: root.opened ? Theme.Motion.liquidStiffness : Theme.Motion.closeStiffness
        damping: root.opened ? Theme.Motion.liquidDamping : Theme.Motion.closeDamping
    }

    PanelWindow {
        id: win

        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {
            item: root.opened ? tracker : edgeStrip
            Region { item: followArea }
        }
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell-sidebar"
        WlrLayershell.keyboardFocus: root.opened && !Services.Capture.ownsInput
            ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        readonly property real panelLeft: width - root.panelMargin - root.panelWidth
        readonly property real panelTop: root.topInset
        readonly property real panelHeight: height - root.topInset - root.panelMargin
        readonly property real dropRadius: root.dropRadius * grow.value
        readonly property real dropX: width - reach.value * grow.value
        readonly property real t: morph.value

        function mix(from, to) { return from + (to - from) * t }

        Item {
            id: edgeStrip
            x: win.width - root.edgeStripWidth
            y: root.topInset
            width: root.edgeStripWidth
            height: win.height - root.topInset
        }

        Item {
            id: followArea
            visible: root.near && !root.opened
            x: win.width - root.followZone
            y: tracker.pointerY - root.followSlack
            width: visible ? root.followZone : 0
            height: visible ? root.followSlack * 2 : 0
        }

        WaterDrop {
            id: drop
            anchors.fill: parent
            visible: root.dropShown
            edge: win.width
            centerX: win.mix(win.dropX, win.panelLeft + root.panelWidth / 2)
            centerY: win.mix(lift.value, win.panelTop + win.panelHeight / 2)
            halfWidth: win.mix(win.dropRadius, root.panelWidth / 2)
            halfHeight: win.mix(win.dropRadius, win.panelHeight / 2)
            radius: win.mix(win.dropRadius, root.panelRadius)
            neckHalfHeight: win.dropRadius * 1.3 * (1 - win.t)
            neckBlend: Math.max(48, 2.4 * (reach.value * grow.value - win.dropRadius)) * grow.value * (1 - win.t)
        }

        MouseArea {
            id: tracker

            property real pointerX: win.width
            property real pointerY: win.height / 2

            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: onDrop && !root.opened ? Qt.PointingHandCursor : Qt.ArrowCursor
            readonly property bool onDrop: root.near && pointerX >= win.dropX - win.dropRadius - 6

            function follow(mouse) {
                if (root.opened) return
                pointerX = mouse.x
                pointerY = mouse.y
            }

            onPositionChanged: mouse => follow(mouse)
            onPressed: mouse => {
                follow(mouse)
                if (!root.opened) {
                    if (mouse.button === Qt.LeftButton && onDrop) root.open()
                    return
                }
                if (!panel.contains(mapToItem(panel, mouse.x, mouse.y)))
                    root.close()
            }
        }

        Item {
            id: panel
            x: drop.centerX - drop.halfWidth
            y: drop.centerY - drop.halfHeight
            width: drop.halfWidth * 2
            height: drop.halfHeight * 2
            clip: true
            opacity: Math.max(0, Math.min(1, (morph.value - 0.6) / 0.3))
            visible: opacity > 0
            focus: root.opened
            Keys.onEscapePressed: root.close()

            TeamView {
                x: win.panelLeft - panel.x
                y: win.panelTop - panel.y
                width: root.panelWidth
                height: win.panelHeight
            }
        }
    }
}
