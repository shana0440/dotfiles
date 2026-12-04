import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../Theme" as Theme

Item {
    id: root

    property string name: ""
    property var card: null
    property string error: ""
    property bool busyChanged: false
    property var outcome: null
    property bool checked: false
    readonly property bool loading: checkProcess.running
    readonly property bool busy: deleteProcess.running
    readonly property bool deletable: name !== "" && !loading && !busy && error === "" && checked && card === null
    readonly property var snapshot: ({ name: name, loading: loading, busy: busy, deletable: deletable, card: card, busyChanged: busyChanged, error: error, outcome: outcome })
    signal finished()
    signal deleted(string name)

    function start(worker) {
        name = worker
        card = null
        error = ""
        busyChanged = false
        outcome = null
        checked = false
        run(checkProcess, ["mei-worker", "check", worker])
    }

    function confirm() {
        if (!deletable) return
        outcome = null
        run(deleteProcess, ["mei-worker", "delete", name])
    }

    function cancel() {
        if (busy) return
        finished()
    }

    function run(process, command) {
        process.command = command
        launch.restart()
        process.running = true
    }

    function receive(text, exitCode) {
        try {
            const result = JSON.parse(text)
            if (exitCode !== 0 && result.ok) throw new Error("mei-worker exited with " + exitCode)
            return result
        } catch (failure) {
            return { ok: false, error: "mei-worker gave no readable result; disk and runtime state are unknown. Check before retrying. " + failure }
        }
    }

    Timer {
        id: launch
        interval: 2000
        onTriggered: root.error = "Could not start mei-worker. Nothing was deleted. Check that mei-worker is installed and executable."
    }

    Process {
        id: checkProcess
        onStarted: launch.stop()
        stdout: StdioCollector { id: checkOutput }
        onExited: exitCode => {
            const result = root.receive(checkOutput.text, exitCode)
            root.card = result.card ?? null
            root.error = result.blocked ? "" : result.error ?? ""
            root.checked = result.ok || !!result.blocked
        }
    }

    Process {
        id: deleteProcess
        onStarted: launch.stop()
        stdout: StdioCollector { id: deleteOutput }
        onExited: exitCode => {
            const result = root.receive(deleteOutput.text, exitCode)
            root.outcome = result
            if (result.ok) {
                root.deleted(root.name)
                return
            }
            if (result.blocked) {
                root.card = result.card
                root.busyChanged = true
            }
            root.error = result.blocked && result.disk === "unchanged" ? "" : result.error
        }
    }

    component Caption: Text {
        color: Theme.Colors.foreground
        font.family: Theme.Fonts.family
        font.pixelSize: 12
        wrapMode: Text.Wrap
        width: parent.width
    }

    component Action: Button {
        id: action
        implicitHeight: 32
        leftPadding: 10
        rightPadding: 10
        font.family: Theme.Fonts.family
        font.pixelSize: 12
        contentItem: Text {
            text: action.text
            font: action.font
            color: action.enabled ? Theme.Colors.foreground : Theme.Colors.muted
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 6
            color: action.down ? Theme.Colors.ring : Theme.Colors.highlight
            border.color: action.activeFocus ? Theme.Colors.info : Theme.Colors.ring
        }
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 16
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: content
            width: parent.width
            spacing: 8

            Caption { text: "Delete worker “" + root.name + "”"; font.pixelSize: 16 }
            Caption { visible: root.loading; text: "Checking whether this worker is busy…"; color: Theme.Colors.muted }
            Caption {
                visible: root.deletable
                text: "This worker is idle. Deleting removes only this worker's definition, then reloads mei. Jobs and cards stay as they are."
            }
            Caption {
                visible: root.card !== null
                text: (root.busyChanged ? "This worker became busy after you opened this." + (root.outcome?.disk === "unchanged" ? " Nothing was deleted. " : " ") : "This worker can't be deleted while it is busy. ")
                    + "It is working on card #" + (root.card?.id ?? "") + " " + (root.card?.title ?? "") + "."
                color: Theme.Colors.warning
            }
            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption { visible: root.busy; text: "Deleting and reloading mei…" }
            Row {
                spacing: 8
                Action { visible: root.deletable; text: "Delete worker"; onClicked: root.confirm() }
                Action { text: root.deletable || root.loading || root.busy ? "Cancel" : "Back"; enabled: !root.busy; onClicked: root.cancel() }
            }
        }
    }
}
