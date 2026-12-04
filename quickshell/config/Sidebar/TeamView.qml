import QtQuick
import QtQuick.Controls
import "../Theme" as Theme
import "../Services" as Services

Item {
    id: root

    readonly property var team: Services.MeiTeam
    property bool creating: false
    property bool creatingWorker: false
    property string deletingWorker: ""
    property string notice: ""
    readonly property var formState: ({ creating: creating, dirty: form.dirty, busy: form.busy, confirmDiscard: form.confirmDiscard, error: form.error, draft: form.draftPreview, modelSuggestionsOpen: form.modelSuggestionsOpen, choices: form.choices, outcome: form.outcome })
    readonly property var workerFormState: ({ creating: creatingWorker, dirty: workerForm.dirty, busy: workerForm.busy, loadingChoices: workerForm.loadingChoices, confirmDiscard: workerForm.confirmDiscard, duplicateName: workerForm.duplicateName, conflict: workerForm.conflict, loadedFrom: workerForm.loadedFrom, error: workerForm.error, draft: workerForm.draftPreview, inherited: workerForm.inherited, modelSuggestionsOpen: workerForm.modelSuggestionsOpen, choices: workerForm.choices, outcome: workerForm.outcome })
    readonly property var workerDeleteState: deletingWorker ? workerDelete.snapshot : null
    signal closeRequested()

    function deleteWorker(name) {
        if (creating || creatingWorker || deletingWorker || workerDelete.loading) return
        deletingWorker = name
        notice = ""
        workerDelete.start(name)
    }
    function confirmDeleteWorker() { if (deletingWorker) workerDelete.confirm() }
    function cancelDeleteWorker() { if (deletingWorker) workerDelete.cancel() }

    function createWorker() {
        if (creating || creatingWorker || deletingWorker) return
        creatingWorker = true
        notice = ""
        workerForm.start()
    }
    function setWorkerDraft(value) { if (creatingWorker && !workerForm.busy) workerForm.setDraft(value) }
    function readWorkerInstructions(offset, limit) { return workerForm.readInstructions(offset, limit) }
    function saveWorker() { if (creatingWorker) workerForm.save() }
    function cancelWorker() { if (creatingWorker) workerForm.requestLeave(false) }
    function discardWorker() { if (creatingWorker) workerForm.discard() }
    function continueWorker() { workerForm.confirmDiscard = false }
    function overwriteWorker() { if (creatingWorker) workerForm.overwrite() }
    function discardWorkerConflict() { if (creatingWorker) workerForm.discardConflict() }

    function createJob() {
        if (creating || creatingWorker || deletingWorker) return
        creating = true
        notice = ""
        form.start()
    }
    function requestClose() {
        if (creating) return form.requestLeave(true)
        if (creatingWorker) return workerForm.requestLeave(true)
        if (workerDelete.busy) return false
        deletingWorker = ""
        return true
    }
    function setDraft(value) { if (creating) form.setDraft(value) }
    function readInstructions(offset, limit) { return form.readInstructions(offset, limit) }
    function save() { if (creating) form.save() }
    function cancel() { if (creating) form.requestLeave(false) }
    function discard() { if (creating) form.discard() }
    function continueEditing() { form.confirmDiscard = false }

    JobForm {
        id: form
        anchors.fill: parent
        visible: root.creating
        onFinished: closeSidebar => {
            root.creating = false
            if (closeSidebar) root.closeRequested()
        }
        onSaved: name => {
            root.creating = false
            root.notice = "Created job “" + name + "”. mei reloaded."
            root.team.refresh()
        }
    }

    WorkerForm {
        id: workerForm
        anchors.fill: parent
        visible: root.creatingWorker
        onFinished: closeSidebar => {
            root.creatingWorker = false
            if (closeSidebar) root.closeRequested()
        }
        onSaved: name => {
            root.creatingWorker = false
            root.notice = (workerForm.outcome.disk === "overwritten" ? "Overwrote" : "Created") + " worker “" + name + "”" + (workerForm.draft.paused ? ", paused until you enable it" : "") + ". mei reloaded." + (workerForm.outcome.warning ? " " + workerForm.outcome.warning : "")
            root.team.refresh()
        }
    }

    WorkerDelete {
        id: workerDelete
        anchors.fill: parent
        visible: root.deletingWorker !== ""
        onFinished: root.deletingWorker = ""
        onDeleted: name => {
            root.deletingWorker = ""
            root.notice = "Deleted worker “" + name + "”. mei reloaded."
            root.team.refresh()
        }
    }

    function stateColor(state) {
        return ({ busy: Theme.Colors.info, paused: Theme.Colors.warning })[state] ?? Theme.Colors.muted
    }

    function listText(items, empty) {
        return items && items.length ? items.join(", ") : empty
    }

    component Label: Text {
        color: Theme.Colors.foreground
        font.family: Theme.Fonts.family
        font.weight: Theme.Fonts.weight
        font.pixelSize: 13
        elide: Text.ElideRight
    }

    component Heading: Label {
        color: Theme.Colors.muted
        font.pixelSize: 12
        topPadding: 8
    }

    component Detail: Row {
        id: detail
        property string name: ""
        property string value: ""
        width: parent.width
        spacing: 8

        Label {
            width: 84
            text: detail.name
            color: Theme.Colors.muted
            font.pixelSize: 11
        }
        Label {
            width: detail.width - 92
            text: detail.value
            font.pixelSize: 11
        }
    }

    component Card: Rectangle {
        default property alias content: column.data
        width: parent.width
        height: column.implicitHeight + 20
        radius: 12
        color: Theme.Colors.highlight
        border.width: 1
        border.color: Theme.Colors.ring

        Column {
            id: column
            x: 12
            y: 10
            width: parent.width - 24
            spacing: 4
        }
    }

    Flickable {
        visible: !root.creating && !root.creatingWorker && root.deletingWorker === ""
        anchors.fill: parent
        anchors.margins: 16
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: content
            width: parent.width
            spacing: 8

            Item {
                width: parent.width
                height: title.implicitHeight

                Label {
                    id: title
                    text: "mei team"
                    font.pixelSize: 16
                }
                Label {
                    anchors.right: parent.right
                    anchors.baseline: title.baseline
                    text: root.team.loading ? "Refreshing" : root.team.loaded ? "Updated " + Qt.formatTime(root.team.checkedAt, "HH:mm") : ""
                    color: Theme.Colors.muted
                    font.pixelSize: 11
                }
            }

            Label {
                width: parent.width
                visible: root.team.error !== ""
                text: root.team.error
                color: Theme.Colors.error
                wrapMode: Text.Wrap
                font.pixelSize: 12
            }

            Label {
                width: parent.width
                visible: root.notice !== ""
                text: root.notice
                wrapMode: Text.Wrap
                color: Theme.Colors.info
            }

            Item {
                width: parent.width
                height: 32
                Heading { text: "Workers"; anchors.verticalCenter: parent.verticalCenter; topPadding: 0 }
                Button {
                    anchors.right: parent.right
                    text: "Add worker"
                    implicitHeight: 32
                    palette.buttonText: Theme.Colors.foreground
                    background: Rectangle { radius: 6; color: Theme.Colors.highlight; border.color: Theme.Colors.ring }
                    onClicked: root.createWorker()
                }
            }

            Repeater {
                model: root.team.workers

                Card {
                    id: worker
                    required property var modelData

                    Item {
                        width: parent.width
                        height: Math.max(workerName.implicitHeight, 28)

                        Label {
                            id: workerName
                            width: parent.width - stateBadge.width - deleteWorkerButton.width - 16
                            anchors.verticalCenter: parent.verticalCenter
                            text: worker.modelData.name + "  \u00b7  " + worker.modelData.job
                        }
                        Rectangle {
                            id: stateBadge
                            anchors.right: deleteWorkerButton.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: stateText.implicitWidth + 16
                            height: 20
                            radius: 10
                            color: Qt.alpha(root.stateColor(worker.modelData.state), 0.18)

                            Label {
                                id: stateText
                                anchors.centerIn: parent
                                text: worker.modelData.state
                                color: root.stateColor(worker.modelData.state)
                                font.pixelSize: 11
                            }
                        }
                        Button {
                            id: deleteWorkerButton
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Delete"
                            Accessible.name: "Delete worker " + worker.modelData.name
                            implicitHeight: 28
                            palette.buttonText: Theme.Colors.foreground
                            background: Rectangle { radius: 6; color: Theme.Colors.background; border.color: deleteWorkerButton.activeFocus ? Theme.Colors.info : Theme.Colors.ring }
                            onClicked: root.deleteWorker(worker.modelData.name)
                        }
                    }
                    Label {
                        width: parent.width
                        text: worker.modelData.card ? "#" + worker.modelData.card.id + "  " + worker.modelData.card.title : "No card"
                        color: worker.modelData.card ? Theme.Colors.foreground : Theme.Colors.muted
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        font.pixelSize: 12
                    }
                }
            }

            Label {
                visible: root.team.loaded && root.team.workers.length === 0 && root.team.error === ""
                text: "No workers"
                color: Theme.Colors.muted
                font.pixelSize: 12
            }

            Item {
                width: parent.width
                height: 32
                Heading { text: "Jobs"; anchors.verticalCenter: parent.verticalCenter; topPadding: 0 }
                Button {
                    anchors.right: parent.right
                    text: "Add job"
                    implicitHeight: 32
                    palette.buttonText: Theme.Colors.foreground
                    background: Rectangle { radius: 6; color: Theme.Colors.highlight; border.color: Theme.Colors.ring }
                    onClicked: root.createJob()
                }
            }

            Repeater {
                model: root.team.jobs

                Card {
                    id: job
                    required property var modelData

                    Label {
                        width: parent.width
                        text: job.modelData.name
                    }
                    Label {
                        width: parent.width
                        visible: !!job.modelData.error
                        text: job.modelData.error ?? ""
                        color: Theme.Colors.error
                        wrapMode: Text.Wrap
                        font.pixelSize: 11
                    }
                    Detail { name: "Model"; value: job.modelData.model ?? "" }
                    Detail { name: "Takes from"; value: root.listText(job.modelData.takesFrom, "nothing") }
                    Detail { name: "Requires tags"; value: root.listText(job.modelData.requiresTags, "none") }
                }
            }

            Label {
                visible: root.team.loaded && root.team.jobs.length === 0
                text: "No jobs"
                color: Theme.Colors.muted
                font.pixelSize: 12
            }
        }
    }
}
