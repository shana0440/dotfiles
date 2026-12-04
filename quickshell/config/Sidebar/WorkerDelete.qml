import QtQuick
import QtQuick.Controls
import "../Theme" as Theme
import "../Services" as Services

Item {
    id: root

    property string name: ""
    property var card: null
    property string error: ""
    property bool busyChanged: false
    property var outcome: null
    property bool checked: false
    readonly property bool loading: checker.running
    readonly property bool busy: deleter.running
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
        checker.run(["worker", "show", worker])
    }

    function confirm() {
        if (!deletable) return
        outcome = null
        deleter.run(["worker", "delete", name])
    }

    function cancel() {
        if (busy) return
        finished()
    }

    Services.MeiCommand {
        id: checker
        onReplied: worker => {
            root.card = worker.holds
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
            root.busyChanged = true
            checker.run(["worker", "show", root.name])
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
                text: "This worker is idle. Deleting removes only this worker's definition. Jobs and cards stay as they are."
            }
            Caption {
                visible: root.card !== null
                text: (root.busyChanged ? "This worker became busy after you opened this. Nothing was deleted. " : "This worker can't be deleted while it is busy. ")
                    + "It is working on card #" + (root.card?.id ?? "") + " " + (root.card?.title ?? "") + "."
                color: Theme.Colors.warning
            }
            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption { visible: root.busy; text: "Deleting…" }
            Row {
                spacing: 8
                Action { visible: root.deletable; text: "Delete worker"; onClicked: root.confirm() }
                Action { text: root.deletable || root.loading || root.busy ? "Cancel" : "Back"; enabled: !root.busy; onClicked: root.cancel() }
            }
        }
    }
}
