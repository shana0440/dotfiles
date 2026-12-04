import QtQuick
import QtQuick.Controls
import "../Theme" as Theme
import "../Services" as Services

Item {
    id: root

    property string name: ""
    property var workers: []
    property string error: ""
    property bool referencesChanged: false
    property var outcome: null
    readonly property bool loading: checker.running
    readonly property bool busy: deleter.running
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
        checker.run(["job", "show", job])
    }

    function confirm() {
        if (!deletable) return
        outcome = null
        deleter.run(["job", "delete", name])
    }

    function cancel() {
        if (busy) return
        finished()
    }

    function paused(worker) {
        return Services.MeiTeam.workers.find(entry => entry.name === worker)?.paused ?? false
    }

    Services.MeiCommand {
        id: checker
        onReplied: job => {
            root.workers = job.workers.map(worker => ({ name: worker, paused: root.paused(worker) }))
            root.checked = true
        }
        onRefused: error => root.error = error
    }

    Services.MeiCommand {
        id: deleter
        onReplied: () => {
            root.outcome = { ok: true }
            root.deleted(root.name)
        }
        onRefused: (error, reason) => {
            root.outcome = { ok: false, error: error, reason: reason }
            if (reason !== "blocked") {
                root.error = error
                return
            }
            root.referencesChanged = true
            checker.run(["job", "show", root.name])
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
                text: "No worker uses this job. Deleting removes only this job's definition. Workers and cards stay as they are."
            }
            Caption {
                visible: root.workers.length > 0
                text: root.referencesChanged
                    ? "Workers started using this job after you opened this. Nothing was deleted. Move or delete these workers first:"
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
            Caption { visible: root.busy; text: "Deleting…" }
            Row {
                spacing: 8
                Action { visible: root.deletable; text: "Delete job"; onClicked: root.confirm() }
                Action { text: root.deletable || root.loading || root.busy ? "Cancel" : "Back"; enabled: !root.busy; onClicked: root.cancel() }
            }
        }
    }
}
