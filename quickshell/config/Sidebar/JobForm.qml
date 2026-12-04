import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../Theme" as Theme

Item {
    id: root

    property var choices: ({ columns: [], tags: [], models: [] })
    property alias selectedColumns: columnPicker.selected
    property alias selectedTags: tagPicker.selected
    property bool confirmDiscard: false
    property bool closeAfterDiscard: false
    property string error: ""
    property var outcome: null
    readonly property bool busy: saveProcess.running
    readonly property bool modelSuggestionsOpen: modelField.suggestionsOpen
    readonly property var draft: ({ name: nameField.text, model: modelField.text, takesFrom: selectedColumns, requiresTags: selectedTags, instructions: instructionsField.text })
    readonly property var draftPreview: Object.assign({}, draft, {
        instructions: readInstructions(0, 512).text,
        instructionsLength: draft.instructions.length,
        instructionsTruncated: draft.instructions.length > 512
    })
    readonly property bool dirty: nameField.text !== "" || modelField.text !== "" || selectedColumns.length > 0 || selectedTags.length > 0 || instructionsField.text !== "" || tagPicker.pending !== ""
    signal finished(bool closeSidebar)
    signal saved(string name)
    onErrorChanged: if (error) Qt.callLater(scrollToEnd)

    function scrollToEnd() { scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height) }

    function start() {
        setDraft({})
        tagPicker.pending = ""
        confirmDiscard = false
        error = ""
        outcome = null
        choices = { columns: [], tags: [], models: [] }
        modelField.reset()
        optionsLaunch.restart()
        optionsProcess.running = true
        scroller.contentY = 0
        nameField.forceActiveFocus()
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
        nameField.text = value.name ?? ""
        modelField.text = value.model ?? ""
        instructionsField.text = value.instructions ?? ""
        selectedColumns = value.takesFrom ?? []
        selectedTags = value.requiresTags ?? []
    }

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
        tagPicker.pending = ""
        confirmDiscard = false
        error = ""
        outcome = null
        finished(closeSidebar)
    }

    function save() {
        if (busy || optionsProcess.running || confirmDiscard) return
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
        id: saveProcess
        command: ["mei-job", "create", "-"]
        onStarted: {
            saveLaunch.stop()
            write(JSON.stringify(root.draft))
            stdinEnabled = false
        }
        stdout: StdioCollector { id: saveOutput }
        stderr: StdioCollector { id: saveErrors }
        onExited: exitCode => {
            try {
                const result = JSON.parse(saveOutput.text)
                root.outcome = result
                if (exitCode !== 0 || !result.ok) {
                    root.error = result.error || saveErrors.text || "Save failed. Check disk and runtime state before retrying."
                    return
                }
                root.saved(result.name)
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
            enabled: !root.busy

            Caption { text: "Create job"; font.pixelSize: 16 }
            Caption { text: "Name is fixed after creation."; color: Theme.Colors.muted }
            Caption { text: "Name" }
            Field { id: nameField; Accessible.name: "Job name"; width: parent.width; placeholderText: "e.g. translator"; selectByMouse: true }
            Caption { text: "Model · provider/id" }
            ModelPicker { id: modelField; models: root.choices.models }
            Caption { text: "Pickup columns · empty means no pickup" }
            ColumnPicker { id: columnPicker; columns: root.choices.columns }
            Caption { text: "Required tags · optional" }
            TagPicker { id: tagPicker; tags: root.choices.tags }
            Caption { text: "Instructions · optional" }
            InstructionsField { id: instructionsField; accessibleName: "Job instructions"; placeholderText: "What should this job do?" }
            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption { visible: root.busy; text: "Saving and reloading mei…" }
            Column {
                width: parent.width
                spacing: 8
                visible: root.confirmDiscard
                Caption { text: "Discard this unsaved job?"; color: Theme.Colors.warning }
                Row {
                    spacing: 8
                    ActionButton { text: "Continue editing"; onClicked: root.confirmDiscard = false }
                    ActionButton { text: "Discard changes"; onClicked: root.discard() }
                }
            }
            Row {
                visible: !root.confirmDiscard
                spacing: 8
                ActionButton { text: "Save job"; enabled: !optionsProcess.running; onClicked: root.save() }
                ActionButton { text: "Cancel"; onClicked: root.requestLeave(false) }
            }
        }
    }
}
