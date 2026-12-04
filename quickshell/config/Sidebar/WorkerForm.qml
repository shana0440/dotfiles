import QtQuick
import QtQuick.Controls
import "../Theme" as Theme
import "../Services" as Services

Item {
    id: root

    readonly property var team: Services.MeiTeam
    readonly property var emptyDraft: ({ name: "", job: "", paused: true, instructions: "", model: null, takesFrom: null, requiresTags: null })
    readonly property var choices: ({
        columns: team.columns,
        tags: team.tags,
        models: team.models,
        jobs: team.jobs.filter(entry => !entry.error).reduce((jobs, entry) => Object.assign(jobs, { [entry.name]: { model: entry.model, takesFrom: entry.takesFrom, requiresTags: entry.requiresTags } }), {}),
        workers: team.workers.map(entry => entry.name)
    })
    property string requestedJob: ""
    property bool confirmDiscard: false
    property bool closeAfterDiscard: false
    property string error: ""
    property var outcome: null
    property var conflict: null
    property var savedDraft: emptyDraft
    property string loadedFrom: ""
    property string editing: ""
    property string baseVersion: ""
    property var heldCard: null
    readonly property bool busy: saver.running || loader.running
    readonly property bool loading: loader.running
    readonly property bool unloaded: editing !== "" && baseVersion === ""
    readonly property bool loadingChoices: team.loading
    readonly property bool modelSuggestionsOpen: modelField.suggestionsOpen
    readonly property string job: jobField.currentIndex >= 0 ? jobField.currentText : ""
    readonly property var inherited: choices.jobs[job] ?? null
    readonly property bool duplicateName: editing === "" && choices.workers.includes(nameField.text)
    readonly property var draft: ({
        name: nameField.text,
        job: job,
        paused: pausedField.checked,
        instructions: instructionsField.text,
        model: overrideModel.checked ? modelField.text : null,
        takesFrom: overrideColumns.checked ? columnPicker.selected : null,
        requiresTags: overrideTags.checked ? tagPicker.selected : null
    })
    readonly property var draftPreview: Object.assign({}, draft, {
        instructions: readInstructions(0, 512).text,
        instructionsLength: draft.instructions.length,
        instructionsTruncated: draft.instructions.length > 512
    })
    readonly property bool dirty: tagPicker.pending !== "" || JSON.stringify(draft) !== JSON.stringify(savedDraft)
    signal finished(bool closeSidebar)
    signal saved(string name)
    signal gone(string name)
    onErrorChanged: if (error) Qt.callLater(scrollToEnd)

    function scrollToEnd() {
        fields.forceLayout()
        scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height)
    }

    function start(name, card) {
        editing = name
        heldCard = card
        baseVersion = ""
        setDraft({})
        savedDraft = JSON.parse(JSON.stringify(draft))
        loadedFrom = ""
        conflict = null
        confirmDiscard = false
        error = ""
        outcome = null
        scroller.contentY = 0
        team.refresh()
        if (name) loader.run(["worker", "show", name])
        else nameField.forceActiveFocus()
    }

    function readInstructions(offset, limit) {
        const text = draft.instructions
        let start = Math.max(0, Math.min(offset, text.length))
        if (splitsSurrogate(text, start)) start--
        let end = Math.min(text.length, start + Math.max(1, Math.min(limit, 4096)))
        if (splitsSurrogate(text, end)) end += end === start + 1 ? 1 : -1
        return { offset: start, totalLength: text.length, text: text.slice(start, end), nextOffset: end < text.length ? end : null }
    }

    function splitsSurrogate(text, offset) {
        const before = text.charCodeAt(offset - 1)
        const after = text.charCodeAt(offset)
        return before >= 0xD800 && before <= 0xDBFF && after >= 0xDC00 && after <= 0xDFFF
    }

    function setDraft(value) {
        nameField.text = editing || (value.name ?? "")
        requestedJob = value.job ?? ""
        jobField.currentIndex = jobField.find(requestedJob)
        pausedField.checked = value.paused ?? true
        instructionsField.text = value.instructions ?? ""
        overrideModel.checked = value.model != null
        modelField.text = value.model ?? ""
        modelField.reset()
        overrideColumns.checked = value.takesFrom != null
        columnPicker.selected = value.takesFrom ?? []
        overrideTags.checked = value.requiresTags != null
        tagPicker.selected = value.requiresTags ?? []
        tagPicker.pending = ""
    }

    function inheritedValue(key) { return inherited ? inherited[key] : (key === "model" ? "" : []) }

    function requestLeave(closeSidebar) {
        if (busy) return false
        modelField.close()
        if (!dirty) {
            finished(closeSidebar)
            return false
        }
        closeAfterDiscard = closeSidebar
        confirmDiscard = true
        Qt.callLater(scrollToEnd)
        return false
    }

    function discard() {
        if (busy || !confirmDiscard) return
        const closeSidebar = closeAfterDiscard
        setDraft({})
        conflict = null
        confirmDiscard = false
        error = ""
        outcome = null
        finished(closeSidebar)
    }

    function save() {
        if (busy || loadingChoices || unloaded || confirmDiscard || conflict) return
        if (duplicateName) {
            error = "A worker named “" + nameField.text + "” already exists. Choose another name; nothing was saved."
            return
        }
        submit(editing ? "update" : "add", baseVersion)
    }

    function overwrite() {
        if (busy || confirmDiscard || !conflict) return
        submit(conflict.missing ? "add" : "update", "")
    }

    function discardConflict() {
        if (busy || confirmDiscard || !conflict) return
        error = ""
        outcome = null
        if (conflict.missing) gone(conflict.name)
        else loader.run(["worker", "show", conflict.name])
    }

    function loaded(worker) {
        const settings = worker.definition.settings
        conflict = null
        setDraft({
            name: worker.name,
            job: settings.job,
            paused: settings.paused,
            instructions: settings.instructions,
            model: settings.model ?? null,
            takesFrom: settings.takes_from ?? null,
            requiresTags: settings.requires_tags ?? null
        })
        savedDraft = JSON.parse(JSON.stringify(draft))
        if (editing) baseVersion = worker.definition.revision
        loadedFrom = editing ? "" : worker.name
        error = ""
    }

    function settings() {
        const value = { job: draft.job, paused: draft.paused, instructions: draft.instructions }
        if (draft.model !== null) value.model = draft.model
        if (draft.takesFrom !== null) value.takes_from = draft.takesFrom
        if (draft.requiresTags !== null) value.requires_tags = draft.requiresTags
        return value
    }

    function submit(action, revision) {
        modelField.close()
        if (overrideTags.checked) tagPicker.commit()
        error = ""
        outcome = null
        saver.run(["worker", action, nameField.text, JSON.stringify(settings())].concat(revision ? ["--revision", revision] : []))
    }

    Services.MeiCommand {
        id: loader
        onReplied: worker => root.loaded(worker)
        onRefused: error => {
            root.error = "Could not load the current settings: " + error + (root.conflict ? "\nYour draft is kept. Retry Discard, or Overwrite." : "\nCancel, then edit the worker again.")
        }
    }

    Services.MeiCommand {
        id: saver
        onReplied: reply => {
            root.outcome = { ok: true, revision: reply.revision }
            root.saved(reply.name)
        }
        onRefused: (error, reason) => {
            root.outcome = { ok: false, error: error, reason: reason }
            const name = root.editing || nameField.text
            const conflicts = {
                conflict: "Worker “" + name + "” was changed outside this form after you opened it.",
                exists: "Worker “" + name + "” was created outside this form after you opened it.",
                missing: "Worker “" + name + "” was deleted outside this form after you opened it."
            }
            root.error = conflicts[reason] ?? error
            if (conflicts[reason]) root.conflict = { name: name, missing: reason === "missing" }
        }
    }

    component Inherited: Caption {
        color: Theme.Colors.muted
        text: root.inherited ? "Inherits " + value + " from " + root.job : "Select a job to see what this inherits."
        property string value
    }

    Flickable {
        id: scroller
        anchors.fill: parent
        anchors.margins: 16
        contentHeight: fields.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: fields
            width: parent.width
            spacing: 8
            enabled: !root.busy

            Caption { text: root.editing ? "Edit worker" : "Create worker"; font.pixelSize: 16 }
            Caption { text: "Name is fixed after creation."; color: Theme.Colors.muted }
            Caption {
                visible: root.editing !== ""
                text: (root.heldCard ? "Holds #" + root.heldCard.id + ", which keeps running. " : "") + "Changes apply from this worker's next card."
                color: Theme.Colors.muted
            }
            Caption { text: "Name" }
            Field {
                id: nameField
                Accessible.name: "Worker name"
                readOnly: root.editing !== ""
                width: parent.width
                placeholderText: "e.g. ada"
                selectByMouse: true
                onTextChanged: if (root.conflict && text !== root.conflict.name) root.conflict = null
            }
            Caption { visible: root.loadedFrom !== "" && nameField.text === root.loadedFrom; text: "Showing the current settings of worker “" + root.loadedFrom + "”. Enter a new name to create another worker, or Cancel."; color: Theme.Colors.warning }
            Caption { visible: root.duplicateName && nameField.text !== root.loadedFrom; text: "A worker named “" + nameField.text + "” already exists. Choose another name."; color: Theme.Colors.warning }
            Caption { text: "Job" }
            ComboBox {
                id: jobField
                width: parent.width
                implicitHeight: 34
                Accessible.name: "Job"
                model: Object.keys(root.choices.jobs)
                currentIndex: -1
                onModelChanged: currentIndex = find(root.requestedJob)
                onActivated: root.requestedJob = currentText
                displayText: currentIndex < 0 ? "Select a job" : currentText
                font.family: Theme.Fonts.family
                font.pixelSize: 12
                contentItem: Text {
                    leftPadding: 10
                    text: jobField.displayText
                    font: jobField.font
                    color: jobField.currentIndex < 0 ? Theme.Colors.muted : Theme.Colors.foreground
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                background: Rectangle { radius: 6; color: Theme.Colors.highlight; border.color: jobField.activeFocus ? Theme.Colors.info : Theme.Colors.ring }
                popup.background: Rectangle { radius: 8; color: Theme.Colors.background; border.color: Theme.Colors.ring }
                delegate: ItemDelegate {
                    required property int index
                    required property string modelData
                    width: jobField.width
                    height: 32
                    highlighted: jobField.highlightedIndex === index
                    contentItem: Text { text: modelData; color: Theme.Colors.foreground; font: jobField.font; verticalAlignment: Text.AlignVCenter }
                    background: Rectangle { radius: 4; color: parent.highlighted || parent.hovered ? Theme.Colors.highlight : "transparent" }
                }
            }

            Caption { text: "Model" }
            Choice {
                id: overrideModel
                text: "Override the job's model"
                onClicked: if (checked) modelField.text = root.inheritedValue("model")
            }
            Inherited { visible: !overrideModel.checked; value: root.inheritedValue("model") || "no model" }
            ModelPicker { id: modelField; visible: overrideModel.checked; models: root.choices.models }

            Caption { text: "Pickup columns" }
            Choice {
                id: overrideColumns
                text: "Override the job's columns"
                onClicked: if (checked) columnPicker.selected = root.inheritedValue("takesFrom")
            }
            Inherited { visible: !overrideColumns.checked; value: root.inheritedValue("takesFrom").join(", ") || "no columns (no pickup)" }
            Caption { visible: overrideColumns.checked; text: "Replaces the job's columns · none selected means no pickup"; color: Theme.Colors.muted }
            ColumnPicker { id: columnPicker; visible: overrideColumns.checked; columns: root.choices.columns }

            Caption { text: "Required tags" }
            Choice {
                id: overrideTags
                text: "Override the job's tags"
                onClicked: if (checked) tagPicker.selected = root.inheritedValue("requiresTags")
                    else tagPicker.pending = ""
            }
            Inherited { visible: !overrideTags.checked; value: root.inheritedValue("requiresTags").join(", ") || "no required tags" }
            Caption { visible: overrideTags.checked; text: "Replaces the job's tags · keep every tag still needed; none means any card"; color: Theme.Colors.muted }
            TagPicker { id: tagPicker; visible: overrideTags.checked; tags: root.choices.tags }

            Caption { text: "Additional instructions · appended to the job's" }
            InstructionsField { id: instructionsField; accessibleName: "Worker instructions"; placeholderText: "Anything this worker does differently" }

            Choice { id: pausedField; text: "Paused"; checked: true }
            Caption {
                text: root.editing ? "A paused worker takes no new cards; a card it holds keeps running."
                    : "New workers start paused and take no cards. Check the settings, then enable the worker by clearing Paused or with “mei worker resume”."
                color: Theme.Colors.muted
            }

            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption {
                visible: root.conflict !== null
                text: root.conflict?.missing ? "Overwrite recreates it from your draft; Discard closes this form." : "Overwrite saves your draft over it; Discard loads its current settings."
                color: Theme.Colors.muted
            }
            Caption { visible: root.busy; text: root.loading ? "Loading the current settings…" : "Saving…" }
            Column {
                width: parent.width
                spacing: 8
                visible: root.confirmDiscard
                Caption { text: root.editing ? "Discard your changes to “" + root.editing + "”?" : "Discard this unsaved worker?"; color: Theme.Colors.warning }
                Row {
                    spacing: 8
                    ActionButton { text: "Continue editing"; onClicked: root.confirmDiscard = false }
                    ActionButton { text: "Discard changes"; onClicked: root.discard() }
                }
            }
            Row {
                visible: root.conflict !== null && !root.confirmDiscard
                spacing: 8
                ActionButton { text: "Overwrite"; onClicked: root.overwrite() }
                ActionButton { text: "Discard"; onClicked: root.discardConflict() }
            }
            Row {
                visible: root.conflict === null && !root.confirmDiscard
                spacing: 8
                ActionButton { text: root.editing ? "Save changes" : "Save worker"; enabled: !root.loadingChoices && !root.unloaded; onClicked: root.save() }
                ActionButton { text: "Cancel"; onClicked: root.requestLeave(false) }
            }
        }
    }
}
