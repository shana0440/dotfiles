import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../Components" as Components
import "../Theme" as Theme
import "../Services" as Services

Scope {
    id: root

    property bool opened: false
    readonly property real dropRadius: 8
    readonly property real shortestReach: 2
    readonly property real longestReach: 5
    readonly property real sensingDistance: 32
    readonly property real fullPullDistance: 8
    readonly property real clickSlack: 2
    readonly property real topInset: 64
    readonly property real panelWidth: 360
    readonly property real panelMargin: 12
    readonly property real panelRadius: 20
    readonly property real pointerX: cursor.globalX - (win.screen ? win.screen.x : 0)
    readonly property real pointerY: cursor.globalY - (win.screen ? win.screen.y : 0)
    readonly property real pointerDistance: win.width - pointerX
    readonly property bool pointerAlongEdge: pointerY >= topInset && pointerY <= win.height && pointerX <= win.width
    readonly property real wantedPull: pointerAlongEdge
        ? Math.max(0, Math.min(1, (sensingDistance - pointerDistance) / (sensingDistance - fullPullDistance)))
        : 0
    readonly property real followY: Math.max(topInset + dropRadius, Math.min(win.height - dropRadius - panelMargin, pointerY))
    readonly property bool dropShown: pull.value > 0.01 || morph.value > 0.01

    function open() {
        if (!opened) Services.MeiTeam.refresh()
        opened = true
    }
    function close() { if (teamView.requestClose()) opened = false }
    function toggle() {
        if (opened) close(); else open()
    }

    IpcHandler {
        target: "sidebar"
        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
        function refresh(): void { Services.MeiTeam.refresh() }
        function createJob(): void { root.open(); teamView.createJob() }
        function editJob(name: string): void { root.open(); teamView.editJob(name) }
        function overwriteJob(): void { teamView.overwrite() }
        function discardJobConflict(): void { teamView.discardConflict() }
        function jobDraft(json: string): void { teamView.setDraft(JSON.parse(json)) }
        function jobInstructions(offset: int, limit: int): string { return JSON.stringify(teamView.readInstructions(offset, limit)) }
        function saveJob(): void { teamView.save() }
        function cancelJob(): void { teamView.cancel() }
        function discardJob(): void { teamView.discard() }
        function continueJob(): void { teamView.continueEditing() }
        function createWorker(): void { root.open(); teamView.createWorker() }
        function editWorker(name: string): void { root.open(); teamView.editWorker(name) }
        function workerDraft(json: string): void { teamView.setWorkerDraft(JSON.parse(json)) }
        function workerInstructions(offset: int, limit: int): string { return JSON.stringify(teamView.readWorkerInstructions(offset, limit)) }
        function saveWorker(): void { teamView.saveWorker() }
        function cancelWorker(): void { teamView.cancelWorker() }
        function discardWorker(): void { teamView.discardWorker() }
        function continueWorker(): void { teamView.continueWorker() }
        function overwriteWorker(): void { teamView.overwriteWorker() }
        function discardWorkerConflict(): void { teamView.discardWorkerConflict() }
        function deleteWorker(name: string): void { root.open(); teamView.deleteWorker(name) }
        function confirmDeleteWorker(): void { teamView.confirmDeleteWorker() }
        function cancelDeleteWorker(): void { teamView.cancelDeleteWorker() }
        function deleteJob(name: string): void { root.open(); teamView.deleteJob(name) }
        function confirmDeleteJob(): void { teamView.confirmDelete() }
        function cancelDeleteJob(): void { teamView.cancelDelete() }
        function state(): string {
            const team = Services.MeiTeam
            return JSON.stringify({
                open: root.opened,
                dropShown: root.dropShown,
                pull: Math.round(pull.value * 100) / 100,
                dropX: Math.round(win.dropX),
                dropY: Math.round(root.followY),
                neckY: Math.round(win.neckY),
                dropRadius: Math.round(win.dropRadius),
                pointer: { x: Math.round(root.pointerX), y: Math.round(root.pointerY) },
                loading: team.loading,
                checkedAt: team.loaded ? team.checkedAt.toISOString() : null,
                error: team.error,
                notice: teamView.notice,
                workers: team.workers,
                jobs: team.jobs,
                jobForm: teamView.formState,
                workerForm: teamView.workerFormState,
                workerDelete: teamView.workerDeleteState,
                jobDelete: teamView.deleteState
            })
        }
    }

    HyprlandCursor {
        id: cursor
        active: !root.opened
        eager: root.dropShown || root.pointerDistance < root.sensingDistance * 2
    }

    Components.Spring {
        id: pull
        to: root.opened ? 1 : root.wantedPull
        stiffness: 170
        damping: 11
    }

    Components.Spring {
        id: reach
        to: Math.max(root.shortestReach, Math.min(root.longestReach, root.pointerDistance))
        stiffness: 220
        damping: 17
    }

    Components.Spring {
        id: neck
        to: root.followY
        stiffness: 10000
        damping: 180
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
            item: root.opened ? tracker : null
            Region { item: headHit; shape: RegionShape.Ellipse }
            Region { item: neckHit }
        }
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell-sidebar"
        WlrLayershell.keyboardFocus: root.opened && !Services.Capture.ownsInput
            ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        readonly property real panelLeft: width - root.panelMargin - root.panelWidth
        readonly property real panelTop: root.topInset
        readonly property real panelHeight: height - root.topInset - root.panelMargin
        readonly property real swell: Math.max(0, Math.min(1.08, pull.value))
        readonly property real dropRadius: root.dropRadius * swell
        readonly property real dropReach: reach.value * Math.pow(Math.min(1, swell), 1.6)
        readonly property real dropX: width - dropReach
        readonly property real stretch: Math.max(0, Math.min(1, dropReach / root.longestReach))
        readonly property real verticalStretch: Math.min(0.15, Math.abs(neck.value - root.followY) / 100)
        readonly property real neckY: root.followY + Math.max(-dropRadius * 0.4,
            Math.min(dropRadius * 0.4, (neck.value - root.followY) * 0.65))
        readonly property bool grabbable: !root.opened && swell > 0.4
        readonly property bool needsPointerFocus: grabbable && !tracker.containsMouse && onDrop(root.pointerX, root.pointerY)
        readonly property real t: morph.value

        function mix(from, to) { return from + (to - from) * t }
        function onDrop(x, y) {
            const dx = x - dropX, dy = y - root.followY
            const onHead = dx * dx + dy * dy <= Math.pow(dropRadius + root.clickSlack, 2)
            const onNeck = x >= dropX && Math.abs(y - neckY) <= drop.neckHalfHeight + root.clickSlack
            return onHead || onNeck
        }

        Item {
            id: headHit
            readonly property real size: win.grabbable ? (win.dropRadius + root.clickSlack) * 2 : 0
            x: win.dropX - size / 2
            y: root.followY - size / 2
            width: size
            height: size
        }

        Item {
            id: neckHit
            x: win.dropX
            y: win.neckY - drop.neckHalfHeight
            width: win.grabbable ? win.width - win.dropX : 0
            height: win.grabbable ? drop.neckHalfHeight * 2 : 0
        }

        WaterDrop {
            id: drop
            anchors.fill: parent
            visible: root.dropShown
            edge: win.width
            clearness: Theme.Colors.clearness * Math.max(0, Math.min(1, win.t))
            centerX: win.mix(win.dropX, win.panelLeft + root.panelWidth / 2)
            centerY: win.mix(root.followY, win.panelTop + win.panelHeight / 2)
            halfWidth: win.mix(win.dropRadius * (1 - win.verticalStretch * 0.4), root.panelWidth / 2)
            halfHeight: win.mix(win.dropRadius * (1 + win.verticalStretch), win.panelHeight / 2)
            radius: win.mix(win.dropRadius * (1 + win.verticalStretch), root.panelRadius)
            neckCenterY: win.mix(win.neckY, win.panelTop + win.panelHeight / 2)
            neckHalfHeight: win.dropRadius * (1.35 - 0.75 * win.stretch) * (1 - win.t)
            neckBlend: 10 * Math.sqrt(Math.min(1, win.swell)) * (1 - win.t)
        }

        Timer {
            interval: 32
            running: win.needsPointerFocus
            onTriggered: Hyprland.dispatch("hl.dsp.cursor.move(hl.get_cursor_pos())")
        }

        MouseArea {
            id: tracker

            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: !root.opened && containsMouse ? Qt.PointingHandCursor : Qt.ArrowCursor

            onPressed: mouse => {
                if (!root.opened) {
                    if (mouse.button === Qt.LeftButton && win.grabbable && win.onDrop(mouse.x, mouse.y)) root.open()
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
                id: teamView
                onCloseRequested: root.opened = false
                x: win.panelLeft - panel.x
                y: win.panelTop - panel.y
                width: root.panelWidth
                height: win.panelHeight
            }
        }
    }
}
