import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../Theme" as Theme

Item {
    id: root

    readonly property var noChoices: ({ columns: [], tags: [], models: [], jobs: {}, workers: [] })
    readonly property var emptyDraft: ({ name: "", job: "", paused: true, instructions: "", model: null, takesFrom: null, requiresTags: null })
    property var choices: noChoices
    property string requestedJob: ""
    property bool confirmDiscard: false
    property bool closeAfterDiscard: false
    property string error: ""
    property var outcome: null
    property var conflict: null
    property var savedDraft: emptyDraft
    property string loadedFrom: ""
    property var request: null
    readonly property bool busy: saveProcess.running || loadProcess.running
    readonly property bool loadingChoices: optionsProcess.running
    readonly property bool modelSuggestionsOpen: modelField.suggestionsOpen
    readonly property string job: jobField.currentIndex >= 0 ? jobField.currentText : ""
    readonly property var inherited: choices.jobs[job] ?? null
    readonly property bool duplicateName: choices.workers.includes(nameField.text)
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
    onErrorChanged: if (error) Qt.callLater(scrollToEnd)

    function scrollToEnd() {
        fields.forceLayout()
        scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height)
    }

    function start() {
        choices = noChoices
        setDraft({})
        savedDraft = emptyDraft
        loadedFrom = ""
        conflict = null
        confirmDiscard = false
        error = ""
        outcome = null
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
        nameField.text = value.name ?? ""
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
        if (busy || loadingChoices || confirmDiscard || conflict) return
        if (duplicateName) {
            error = "A worker named “" + nameField.text + "” already exists. Choose another name; nothing was saved."
            return
        }
        submit(null)
    }

    function overwrite() {
        if (busy || confirmDiscard || !conflict) return
        submit(conflict.version)
    }

    function discardConflict() {
        if (busy || confirmDiscard || !conflict) return
        error = ""
        outcome = null
        loadProcess.command = ["mei-worker", "load", conflict.name]
        loadLaunch.restart()
        loadProcess.running = true
    }

    function loaded(result) {
        if (!result.ok && !result.removed) {
            error = "Could not load the current settings: " + (result.error || "unknown error") + "\nYour draft is kept. Retry Discard, or Overwrite."
            return
        }
        choices = { columns: result.columns, tags: result.tags, models: result.models, jobs: result.jobs, workers: result.workers }
        conflict = null
        if (result.removed) {
            error = result.error
            return
        }
        setDraft(result.worker)
        savedDraft = JSON.parse(JSON.stringify(draft))
        loadedFrom = result.worker.name
        error = result.warning
    }

    function withJob(name, settings) {
        choices = Object.assign({}, choices, { jobs: Object.assign({}, choices.jobs, { [name]: settings }) })
        jobField.currentIndex = jobField.find(requestedJob)
    }

    function submit(version) {
        modelField.close()
        if (overrideTags.checked) tagPicker.commit()
        error = ""
        outcome = null
        request = Object.assign({}, draft, { reviewedJob: inherited, overwrite: version })
        saveProcess.stdinEnabled = true
        saveLaunch.restart()
        saveProcess.running = true
    }

    Timer {
        id: optionsLaunch
        interval: 2000
        onTriggered: if (!optionsProcess.running) root.error = "Could not start mei-worker to load choices. Check that mei-worker is installed and executable, then reopen the form."
    }

    Timer {
        id: saveLaunch
        interval: 2000
        onTriggered: {
            if (saveProcess.running) return
            root.outcome = { ok: false, disk: "unchanged", runtime: "unchanged" }
            root.error = "Could not start mei-worker. Nothing was saved; your draft is retained. Check that mei-worker is installed and executable, then retry."
        }
    }

    Timer {
        id: loadLaunch
        interval: 2000
        onTriggered: if (!loadProcess.running) root.error = "Could not start mei-worker to load the current settings. Your draft is kept. Check that mei-worker is installed and executable, then retry Discard."
    }

    Process {
        id: loadProcess
        onStarted: loadLaunch.stop()
        stdout: StdioCollector { id: loadOutput }
        stderr: StdioCollector { id: loadErrors }
        onExited: exitCode => {
            try {
                root.loaded(JSON.parse(loadOutput.text))
            } catch (failure) {
                root.error = "Could not load the current settings: " + (loadErrors.text || failure) + "\nYour draft is kept. Retry Discard, or Overwrite."
            }
        }
    }

    Process {
        id: optionsProcess
        onStarted: optionsLaunch.stop()
        command: ["mei-worker", "options"]
        stdout: StdioCollector { id: optionsOutput }
        stderr: StdioCollector { id: optionsErrors }
        onExited: exitCode => {
            try {
                const result = JSON.parse(optionsOutput.text)
                if (exitCode !== 0 || result.error) throw new Error(result.error || optionsErrors.text)
                root.choices = result
                jobField.currentIndex = jobField.find(root.requestedJob)
            } catch (failure) {
                root.error = "Could not load choices: " + failure
            }
        }
    }

    Process {
        id: saveProcess
        command: ["mei-worker", "create", "-"]
        onStarted: {
            saveLaunch.stop()
            write(JSON.stringify(root.request))
            stdinEnabled = false
        }
        stdout: StdioCollector { id: saveOutput }
        stderr: StdioCollector { id: saveErrors }
        onExited: exitCode => {
            try {
                const result = JSON.parse(saveOutput.text)
                root.outcome = result
                if (result.conflict === "job") root.withJob(result.job, result.current)
                if (result.conflict === "worker") root.conflict = { name: root.request.name, version: result.version }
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

            Caption { text: "Create worker"; font.pixelSize: 16 }
            Caption { text: "Name is fixed after creation."; color: Theme.Colors.muted }
            Caption { text: "Name" }
            Field {
                id: nameField
                Accessible.name: "Worker name"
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
            Caption { text: "New workers start paused and take no cards. Check the settings, then enable the worker by clearing Paused or with “mei worker resume”."; color: Theme.Colors.muted }

            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption { visible: root.busy; text: "Saving and reloading mei…" }
            Column {
                width: parent.width
                spacing: 8
                visible: root.confirmDiscard
                Caption { text: "Discard this unsaved worker?"; color: Theme.Colors.warning }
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
                ActionButton { text: "Save worker"; enabled: !root.loadingChoices; onClicked: root.save() }
                ActionButton { text: "Cancel"; onClicked: root.requestLeave(false) }
            }
        }
    }
}
