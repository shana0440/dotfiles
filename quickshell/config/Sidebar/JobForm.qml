import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../Theme" as Theme
import "../Services" as Services

Item {
    id: root

    property var choices: ({ columns: [], tags: [], models: [] })
    property alias selectedColumns: columnPicker.selected
    property alias selectedTags: tagPicker.selected
    property bool confirmDiscard: false
    property bool closeAfterDiscard: false
    property string error: ""
    property var outcome: null
    property string editing: ""
    property var revision: ""
    property var loaded: null
    property var affectedWorkers: []
    property bool normalizes: false
    property string problem: ""
    property bool conflict: false
    readonly property bool loading: showProcess.running
    readonly property bool busy: saveProcess.running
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
    signal saved(string name, string note)
    signal gone(string name)
    onErrorChanged: if (error) Qt.callLater(scrollToEnd)

    function scrollToEnd() { scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height) }

    function start(name) {
        editing = name ?? ""
        loaded = null
        revision = ""
        affectedWorkers = []
        normalizes = false
        problem = ""
        conflict = false
        setDraft({})
        tagPicker.pending = ""
        confirmDiscard = false
        error = ""
        outcome = null
        choices = { columns: [], tags: [], models: [] }
        modelField.reset()
        optionsLaunch.restart()
        optionsProcess.running = true
        if (editing) showProcess.running = true
        scroller.contentY = 0
        if (editing) modelField.focusInput()
        else nameField.forceActiveFocus()
    }

    function workerState(name) {
        const worker = Services.MeiTeam.workers.find(entry => entry.name === name)
        if (!worker) return "not loaded by mei"
        return worker.card ? "busy on #" + worker.card.id : worker.state
    }

    function applyDefinition(result) {
        revision = result.revision
        affectedWorkers = result.workers
        normalizes = result.normalizes
        problem = result.problem ?? ""
        conflict = false
        confirmDiscard = false
        tagPicker.pending = ""
        loaded = result.draft
        setDraft(result.draft)
    }

    function overwrite() {
        if (!conflict || busy || loading) return
        revision = outcome.currentRevision
        conflict = false
        save()
    }

    function discardConflict() {
        if (!conflict || busy || loading) return
        showProcess.running = true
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
        if (loading) showProcess.running = false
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
        if (busy || optionsProcess.running || loading || confirmDiscard || conflict || (editing && !loaded)) return
        modelField.close()
        tagPicker.commit()
        error = ""
        outcome = null
        saveProcess.stdinEnabled = true
        saveLaunch.restart()
        saveProcess.running = true
    }

    Timer {
        id: optionsLaunch
        interval: 2000
        onTriggered: if (!optionsProcess.running) root.error = "Could not start mei-job to load choices. Check that mei-job is installed and executable, then reopen the form."
    }

    Timer {
        id: saveLaunch
        interval: 2000
        onTriggered: {
            if (saveProcess.running) return
            root.outcome = { ok: false, disk: "unchanged", runtime: "unchanged" }
            root.error = "Could not start mei-job. Nothing was saved; your draft is retained. Check that mei-job is installed and executable, then retry."
        }
    }

    Process {
        id: optionsProcess
        onStarted: optionsLaunch.stop()
        command: ["mei-job", "options"]
        stdout: StdioCollector { id: optionsOutput }
        stderr: StdioCollector { id: optionsErrors }
        onExited: exitCode => {
            try {
                const result = JSON.parse(optionsOutput.text)
                if (exitCode !== 0 || result.error) throw new Error(result.error || optionsErrors.text)
                root.choices = result
            } catch (failure) {
                root.error = "Could not load choices: " + failure
            }
        }
    }

    Process {
        id: showProcess
        command: ["mei-job", "show", root.editing]
        stdout: StdioCollector { id: showOutput }
        stderr: StdioCollector { id: showErrors }
        onExited: exitCode => {
            try {
                const result = JSON.parse(showOutput.text)
                if (result.missing && root.conflict) {
                    root.loaded = null
                    root.conflict = false
                    root.error = ""
                    root.outcome = null
                    root.gone(root.editing)
                    return
                }
                if (exitCode !== 0 || !result.ok) throw new Error(result.error || showErrors.text)
                if (root.conflict) {
                    root.error = ""
                    root.outcome = null
                }
                root.applyDefinition(result)
            } catch (failure) {
                root.error = "Could not load job “" + root.editing + "”: " + failure.message +
                    (root.conflict ? "\nYour draft is retained. Fix the file and Discard again, or Overwrite it with your draft." : "")
            }
        }
    }

    Process {
        id: saveProcess
        command: ["mei-job", root.editing ? "update" : "create", "-"]
        onStarted: {
            saveLaunch.stop()
            write(JSON.stringify(root.editing ? Object.assign({ revision: root.revision }, root.draft) : root.draft))
            stdinEnabled = false
        }
        stdout: StdioCollector { id: saveOutput }
        stderr: StdioCollector { id: saveErrors }
        onExited: exitCode => {
            try {
                const result = JSON.parse(saveOutput.text)
                root.outcome = result
                root.conflict = !!result.conflict
                if (exitCode !== 0 || !result.ok) {
                    root.error = result.error || saveErrors.text || "Save failed. Check disk and runtime state before retrying."
                    return
                }
                root.saved(result.name, result.note ?? "")
            } catch (failure) {
                root.error = "Save result unavailable; disk/runtime state is unknown. Check before retrying. " + failure
            }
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
            ColumnPicker { id: columnPicker; columns: root.choices.columns; showRetired: !optionsProcess.running }
            Caption { text: "Required tags · optional" }
            TagPicker { id: tagPicker; tags: root.choices.tags }
            Caption { text: "Instructions · optional" }
            InstructionsField { id: instructionsField; accessibleName: "Job instructions"; placeholderText: "What should this job do?" }
            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption { visible: root.problem !== "" && root.loaded !== null && !root.dirty; text: "The saved settings cannot be saved as they are. " + root.problem; color: Theme.Colors.warning }
            Caption { visible: root.normalizes && root.loaded !== null; text: "Saving rewrites this file in standard form; comments and custom formatting are not kept."; color: Theme.Colors.muted }
            Caption { visible: root.busy; text: "Saving and reloading mei…" }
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
                ActionButton { text: "Save job"; enabled: !optionsProcess.running && (!root.editing || root.loaded !== null); onClicked: root.save() }
                ActionButton { text: "Cancel"; onClicked: root.requestLeave(false) }
            }
        }
    }
}
