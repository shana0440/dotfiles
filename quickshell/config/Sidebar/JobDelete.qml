import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../Theme" as Theme

Item {
    id: root

    property string name: ""
    property var workers: []
    property string error: ""
    property bool referencesChanged: false
    property var outcome: null
    readonly property bool loading: checkProcess.running
    readonly property bool busy: deleteProcess.running
    property bool checked: false
    readonly property bool deletable: name !== "" && !loading && !busy && error === "" && checked && workers.length === 0
    readonly property var snapshot: ({ name: name, loading: loading, busy: busy, deletable: deletable, workers: workers, referencesChanged: referencesChanged, error: error, outcome: outcome })
    signal finished()
    signal deleted(string name)

    function start(job) {
        name = job
        workers = []
        error = ""
        referencesChanged = false
        outcome = null
        checked = false
        run(checkProcess, ["mei-job", "check", job])
    }

    function confirm() {
        if (!deletable) return
        outcome = null
        run(deleteProcess, ["mei-job", "delete", name])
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
            if (exitCode !== 0 && result.ok) throw new Error("mei-job exited with " + exitCode)
            return result
        } catch (failure) {
            return { ok: false, error: "mei-job gave no readable result; disk and runtime state are unknown. Check before retrying. " + failure }
        }
    }

    Timer {
        id: launch
        interval: 2000
        onTriggered: root.error = "Could not start mei-job. Nothing was deleted. Check that mei-job is installed and executable."
    }

    Process {
        id: checkProcess
        onStarted: launch.stop()
        stdout: StdioCollector { id: checkOutput }
        onExited: exitCode => {
            const result = root.receive(checkOutput.text, exitCode)
            root.workers = result.workers ?? []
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
                root.workers = result.workers
                root.referencesChanged = true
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

            Caption { text: "Delete job “" + root.name + "”"; font.pixelSize: 16 }
            Caption { visible: root.loading; text: "Checking which workers use this job…"; color: Theme.Colors.muted }
            Caption {
                visible: root.deletable
                text: "No worker uses this job. Deleting removes only this job's definition, then reloads mei. Workers and cards stay as they are."
            }
            Caption {
                visible: root.workers.length > 0
                text: root.referencesChanged
                    ? "Workers started using this job after you opened this." + (root.outcome?.disk === "unchanged" ? " Nothing was deleted." : "") + " Move or delete these workers first:"
                    : "This job can't be deleted while workers use it. Move or delete these workers first:"
                color: Theme.Colors.warning
            }
            Repeater {
                model: root.workers
                Caption {
                    required property var modelData
                    text: "·  " + modelData.name + (modelData.paused ? "  (paused)" : "")
                }
            }
            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption { visible: root.busy; text: "Deleting and reloading mei…" }
            Row {
                spacing: 8
                Action { visible: root.deletable; text: "Delete job"; onClicked: root.confirm() }
                Action { text: root.deletable || root.loading || root.busy ? "Cancel" : "Back"; enabled: !root.busy; onClicked: root.cancel() }
            }
        }
    }
}
