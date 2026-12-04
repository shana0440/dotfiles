import QtQuick
import QtQuick.Controls
import "../Theme" as Theme
import "../Services" as Services

Item {
    id: root

    readonly property var team: Services.MeiTeam
    readonly property var choices: ({ columns: team.columns, tags: team.tags, models: team.models })
    property alias selectedColumns: columnPicker.selected
    property alias selectedTags: tagPicker.selected
    property bool confirmDiscard: false
    property bool closeAfterDiscard: false
    property string error: ""
    property var outcome: null
    property string editing: ""
    property string revision: ""
    property var loaded: null
    property var affectedWorkers: []
    property string problem: ""
    property bool conflict: false
    property bool missing: false
    readonly property bool loading: loader.running
    readonly property bool busy: saver.running
    readonly property bool modelSuggestionsOpen: modelField.suggestionsOpen
    readonly property var draft: ({ name: nameField.text, model: modelField.text, takesFrom: selectedColumns, requiresTags: selectedTags, instructions: instructionsField.text })
    readonly property var draftPreview: Object.assign({}, draft, {
        instructions: readInstructions(0, 512).text,
        instructionsLength: draft.instructions.length,
        instructionsTruncated: draft.instructions.length > 512
    })
    readonly property bool dirty: tagPicker.pending !== "" || (editing ? loaded !== null && JSON.stringify(draft) !== JSON.stringify(loaded) : JSON.stringify(draft) !== JSON.stringify(emptyDraft))
    readonly property var emptyDraft: ({ name: "", model: "", takesFrom: [], requiresTags: [], instructions: "" })
    signal finished(bool closeSidebar)
    signal saved(string name)
    signal gone(string name)
    onErrorChanged: if (error) Qt.callLater(scrollToEnd)

    function scrollToEnd() { scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height) }

    function start(name) {
        editing = name ?? ""
        loaded = null
        revision = ""
        affectedWorkers = []
        problem = ""
        conflict = false
        missing = false
        setDraft({})
        tagPicker.pending = ""
        confirmDiscard = false
        error = ""
        outcome = null
        modelField.reset()
        team.refresh()
        if (editing) loader.run(["job", "show", editing])
        scroller.contentY = 0
        if (editing) modelField.focusInput()
        else nameField.forceActiveFocus()
    }

    function workerState(name) {
        const worker = team.workers.find(entry => entry.name === name)
        if (!worker) return "not loaded by mei"
        return worker.card ? "busy on #" + worker.card.id : worker.state
    }

    function applyDefinition(job) {
        const settings = job.settings ?? { model: "", takes_from: [], requires_tags: [], instructions: "" }
        revision = job.revision
        affectedWorkers = job.workers
        problem = job.error ?? ""
        conflict = false
        missing = false
        confirmDiscard = false
        tagPicker.pending = ""
        loaded = { name: job.name, model: settings.model, takesFrom: settings.takes_from, requiresTags: settings.requires_tags, instructions: settings.instructions }
        setDraft(loaded)
    }

    function overwrite() {
        if (!conflict || busy || loading) return
        submit(missing ? "add" : "update", "")
    }

    function discardConflict() {
        if (!conflict || busy || loading) return
        if (missing) {
            loaded = null
            conflict = false
            error = ""
            outcome = null
            gone(editing)
            return
        }
        loader.run(["job", "show", editing])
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
        if (busy) return
        nameField.text = editing || (value.name ?? "")
        modelField.text = value.model ?? ""
        instructionsField.text = value.instructions ?? ""
        selectedColumns = value.takesFrom ?? []
        selectedTags = value.requiresTags ?? []
    }

    function requestLeave(closeSidebar) {
        if (busy) return false
        if (loading) loader.running = false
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
        loaded = null
        setDraft({})
        tagPicker.pending = ""
        confirmDiscard = false
        conflict = false
        error = ""
        outcome = null
        finished(closeSidebar)
    }

    function save() {
        if (busy || team.loading || loading || confirmDiscard || conflict || (editing && !loaded)) return
        submit(editing ? "update" : "add", revision)
    }

    function submit(action, version) {
        modelField.close()
        tagPicker.commit()
        error = ""
        outcome = null
        const settings = { model: draft.model, takes_from: draft.takesFrom, requires_tags: draft.requiresTags, instructions: draft.instructions }
        saver.run(["job", action, draft.name, JSON.stringify(settings)].concat(version ? ["--revision", version] : []))
    }

    Services.MeiCommand {
        id: loader
        onReplied: job => {
            if (root.conflict) {
                root.error = ""
                root.outcome = null
            }
            root.applyDefinition(job)
        }
        onRefused: (error, reason) => {
            if (reason === "missing" && root.conflict) {
                root.missing = true
                root.discardConflict()
                return
            }
            root.error = "Could not load job “" + root.editing + "”: " + error +
                (root.conflict ? "\nYour draft is retained. Fix the file and Discard again, or Overwrite it with your draft." : "")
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
            const name = root.draft.name
            const messages = {
                exists: "A job named “" + name + "” already exists. Choose another name; nothing was saved.",
                conflict: "Job “" + name + "” was changed outside this form after you opened it. Overwrite saves your draft over it; Discard loads the current settings.",
                missing: "Job “" + name + "” was deleted outside this form after you opened it. Overwrite recreates it from your draft; Discard drops your draft."
            }
            root.error = messages[reason] ?? error
            root.conflict = root.editing !== "" && (reason === "conflict" || reason === "missing")
            root.missing = reason === "missing"
        }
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
            enabled: !root.busy && !root.loading

            Caption { text: root.editing ? "Edit job" : "Create job"; font.pixelSize: 16 }
            Caption { text: root.editing ? "Changes apply to cards workers take after saving; active cards keep running." : "Name is fixed after creation."; color: Theme.Colors.muted }
            Caption { text: "Name" }
            Field { id: nameField; Accessible.name: "Job name"; width: parent.width; placeholderText: "e.g. translator"; selectByMouse: true; readOnly: root.editing !== ""; color: readOnly ? Theme.Colors.muted : Theme.Colors.foreground }
            Caption { visible: root.editing !== ""; text: "Used by" }
            Caption {
                visible: root.editing !== "" && root.loaded !== null
                text: root.affectedWorkers.length ? root.affectedWorkers.map(name => name + " · " + root.workerState(name)).join("\n") : "No workers use this job."
                color: root.affectedWorkers.length ? Theme.Colors.foreground : Theme.Colors.muted
            }
            Caption { visible: root.loading; text: "Loading job settings…"; color: Theme.Colors.muted }
            Caption { text: "Model · provider/id" }
            ModelPicker { id: modelField; models: root.choices.models }
            Caption { text: "Pickup columns · empty means no pickup" }
            ColumnPicker { id: columnPicker; columns: root.choices.columns; showRetired: !root.team.loading }
            Caption { text: "Required tags · optional" }
            TagPicker { id: tagPicker; tags: root.choices.tags }
            Caption { text: "Instructions · optional" }
            InstructionsField { id: instructionsField; accessibleName: "Job instructions"; placeholderText: "What should this job do?" }
            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption { visible: root.problem !== "" && root.loaded !== null; text: "This job's file is invalid, so its settings could not be loaded. Saving replaces it with the settings above.\n" + root.problem; color: Theme.Colors.warning }
            Caption { visible: root.busy; text: "Saving…" }
            Column {
                width: parent.width
                spacing: 8
                visible: root.confirmDiscard
                Caption { text: root.editing ? "Discard your changes to this job?" : "Discard this unsaved job?"; color: Theme.Colors.warning }
                Row {
                    spacing: 8
                    ActionButton { text: "Continue editing"; onClicked: root.confirmDiscard = false }
                    ActionButton { text: "Discard changes"; onClicked: root.discard() }
                }
            }
            Row {
                visible: root.conflict && !root.confirmDiscard
                spacing: 8
                ActionButton { text: "Overwrite"; onClicked: root.overwrite() }
                ActionButton { text: "Discard"; onClicked: root.discardConflict() }
            }
            Row {
                visible: !root.confirmDiscard && !root.conflict
                spacing: 8
                ActionButton { text: "Save job"; enabled: !root.team.loading && (!root.editing || root.loaded !== null); onClicked: root.save() }
                ActionButton { text: "Cancel"; onClicked: root.requestLeave(false) }
            }
        }
    }
}
