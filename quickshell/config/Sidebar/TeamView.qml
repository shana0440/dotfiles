import QtQuick
import QtQuick.Controls
import "../Theme" as Theme
import "../Services" as Services

Item {
    id: root

    readonly property var team: Services.MeiTeam
    property string deleting: ""
    readonly property var deleteState: deleting ? deleteView.snapshot : null
    property string deletingWorker: ""
    readonly property var workerDeleteState: deletingWorker ? workerDelete.snapshot : null
    property bool formOpen: false
    property bool workerFormOpen: false
    property string notice: ""
    readonly property var formState: ({ creating: formOpen && !form.editing, editing: formOpen ? form.editing : "", loading: form.loading, affectedWorkers: form.affectedWorkers.map(name => ({ name: name, state: form.workerState(name) })), normalizes: form.normalizes, problem: form.problem, conflict: form.conflict, dirty: form.dirty, busy: form.busy, confirmDiscard: form.confirmDiscard, error: form.error, draft: form.draftPreview, modelSuggestionsOpen: form.modelSuggestionsOpen, choices: form.choices, outcome: form.outcome })
    readonly property var workerFormState: ({ creating: workerFormOpen && !workerForm.editing, editing: workerFormOpen ? workerForm.editing : "", loading: workerForm.loading, heldCard: workerForm.heldCard, dirty: workerForm.dirty, busy: workerForm.busy, loadingChoices: workerForm.loadingChoices, confirmDiscard: workerForm.confirmDiscard, duplicateName: workerForm.duplicateName, conflict: workerForm.conflict, loadedFrom: workerForm.loadedFrom, error: workerForm.error, draft: workerForm.draftPreview, inherited: workerForm.inherited, modelSuggestionsOpen: workerForm.modelSuggestionsOpen, choices: workerForm.choices, outcome: workerForm.outcome })
    signal closeRequested()

    function deleteWorker(name) {
        if (formOpen || workerFormOpen || deleting || deletingWorker || workerDelete.loading) return
        deletingWorker = name
        notice = ""
        workerDelete.start(name)
    }
    function confirmDeleteWorker() { if (deletingWorker) workerDelete.confirm() }
    function cancelDeleteWorker() { if (deletingWorker) workerDelete.cancel() }

    function openWorkerForm(name) {
        if (formOpen || workerFormOpen || deleting || deletingWorker) return
        workerFormOpen = true
        notice = ""
        const worker = team.workers.find(entry => entry.name === name)
        workerForm.start(name, worker ? worker.card : null)
    }
    function createWorker() { openWorkerForm("") }
    function editWorker(name) { openWorkerForm(name) }
    function setWorkerDraft(value) { if (workerFormOpen && !workerForm.busy) workerForm.setDraft(value) }
    function readWorkerInstructions(offset, limit) { return workerForm.readInstructions(offset, limit) }
    function saveWorker() { if (workerFormOpen) workerForm.save() }
    function cancelWorker() { if (workerFormOpen) workerForm.requestLeave(false) }
    function discardWorker() { if (workerFormOpen) workerForm.discard() }
    function continueWorker() { workerForm.confirmDiscard = false }
    function overwriteWorker() { if (workerFormOpen) workerForm.overwrite() }
    function discardWorkerConflict() { if (workerFormOpen) workerForm.discardConflict() }

    function openForm(name) {
        if (formOpen || workerFormOpen || deleting || deletingWorker) return
        formOpen = true
        notice = ""
        if (name) team.refresh()
        form.start(name)
    }
    function createJob() { openForm("") }
    function editJob(name) { openForm(name) }
    function requestClose() {
        if (formOpen) return form.requestLeave(true)
        if (workerFormOpen) return workerForm.requestLeave(true)
        if (workerDelete.busy || deleteView.busy) return false
        deletingWorker = ""
        deleting = ""
        return true
    }
    function deleteJob(name) {
        if (formOpen || workerFormOpen || deleting || deletingWorker || deleteView.loading) return
        deleting = name
        notice = ""
        deleteView.start(name)
    }
    function confirmDelete() { if (deleting) deleteView.confirm() }
    function cancelDelete() { if (deleting) deleteView.cancel() }
    function setDraft(value) { if (formOpen) form.setDraft(value) }
    function readInstructions(offset, limit) { return form.readInstructions(offset, limit) }
    function save() { if (formOpen) form.save() }
    function cancel() { if (formOpen) form.requestLeave(false) }
    function discard() { if (formOpen) form.discard() }
    function continueEditing() { form.confirmDiscard = false }
    function overwrite() { if (formOpen) form.overwrite() }
    function discardConflict() { if (formOpen) form.discardConflict() }

    JobForm {
        id: form
        anchors.fill: parent
        visible: root.formOpen
        onFinished: closeSidebar => {
            root.formOpen = false
            if (closeSidebar) root.closeRequested()
        }
        onSaved: (name, note) => {
            root.notice = (form.outcome.disk === "recreated" ? "Recreated" : form.editing ? "Updated" : "Created") + " job “" + name + "”. mei reloaded." + (note ? " " + note : "")
            root.formOpen = false
            root.team.refresh()
        }
        onGone: name => {
            root.notice = "Job “" + name + "” was deleted outside the sidebar; discarded your draft."
            root.formOpen = false
            root.team.refresh()
        }
    }

    JobDelete {
        id: deleteView
        anchors.fill: parent
        visible: root.deleting !== ""
        onFinished: root.deleting = ""
        onDeleted: name => {
            root.deleting = ""
            root.notice = "Deleted job “" + name + "”. mei reloaded."
            root.team.refresh()
        }
    }

    WorkerForm {
        id: workerForm
        anchors.fill: parent
        visible: root.workerFormOpen
        onFinished: closeSidebar => {
            root.workerFormOpen = false
            if (closeSidebar) root.closeRequested()
        }
        onSaved: name => {
            root.workerFormOpen = false
            const done = ({ created: "Created", overwritten: "Overwrote", updated: "Updated", recreated: "Recreated" })[workerForm.outcome.disk]
            const paused = !workerForm.draft.paused ? "" : workerForm.editing ? ", paused" : ", paused until you enable it"
            const applies = workerForm.editing ? " Changes apply from its next card." : ""
            root.notice = done + " worker “" + name + "”" + paused + ". mei reloaded." + applies + (workerForm.outcome.warning ? " " + workerForm.outcome.warning : "")
            root.team.refresh()
        }
        onGone: name => {
            root.workerFormOpen = false
            root.notice = "Worker “" + name + "” was deleted outside the sidebar."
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
        visible: !root.formOpen && !root.workerFormOpen && root.deletingWorker === "" && root.deleting === ""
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
                            width: parent.width - stateBadge.width - editButton.width - deleteWorkerButton.width - 24
                            anchors.verticalCenter: parent.verticalCenter
                            text: worker.modelData.name + "  \u00b7  " + worker.modelData.job
                        }
                        Rectangle {
                            id: stateBadge
                            anchors.right: editButton.left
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
                            id: editButton
                            anchors.right: deleteWorkerButton.left
                            anchors.rightMargin: 8
                            text: "Edit"
                            Accessible.name: "Edit worker " + worker.modelData.name
                            implicitHeight: 28
                            palette.buttonText: Theme.Colors.foreground
                            background: Rectangle { radius: 6; color: Theme.Colors.background; border.color: editButton.activeFocus ? Theme.Colors.info : Theme.Colors.ring }
                            onClicked: root.editWorker(worker.modelData.name)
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

                    Item {
                        width: parent.width
                        height: 28
                        Label {
                            width: parent.width - editButton.width - deleteButton.width - 16
                            anchors.verticalCenter: parent.verticalCenter
                            text: job.modelData.name
                        }
                        Button {
                            id: editButton
                            anchors.right: deleteButton.left
                            anchors.rightMargin: 8
                            text: "Edit"
                            Accessible.name: "Edit job " + job.modelData.name
                            implicitHeight: 28
                            palette.buttonText: Theme.Colors.foreground
                            background: Rectangle { radius: 6; color: Theme.Colors.background; border.color: editButton.activeFocus ? Theme.Colors.info : Theme.Colors.ring }
                            onClicked: root.editJob(job.modelData.name)
                        }
                        Button {
                            id: deleteButton
                            anchors.right: parent.right
                            text: "Delete"
                            Accessible.name: "Delete job " + job.modelData.name
                            implicitHeight: 28
                            palette.buttonText: Theme.Colors.foreground
                            background: Rectangle { radius: 6; color: Theme.Colors.background; border.color: deleteButton.activeFocus ? Theme.Colors.info : Theme.Colors.ring }
                            onClicked: root.deleteJob(job.modelData.name)
                        }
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
