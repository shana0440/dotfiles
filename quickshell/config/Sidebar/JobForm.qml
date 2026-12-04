import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import "../Theme" as Theme

Item {
    id: root

    property var choices: ({ columns: [], tags: [], models: [] })
    property var selectedColumns: []
    property var selectedTags: []
    property bool confirmDiscard: false
    property bool closeAfterDiscard: false
    property string error: ""
    property var outcome: null
    readonly property bool busy: saveProcess.running
    readonly property bool modelSuggestionsOpen: modelPopup.opened
    readonly property var draft: ({ name: nameField.text, model: modelField.text, takesFrom: selectedColumns, requiresTags: selectedTags, instructions: instructionsField.text })
    readonly property var draftPreview: Object.assign({}, draft, {
        instructions: readInstructions(0, 512).text,
        instructionsLength: draft.instructions.length,
        instructionsTruncated: draft.instructions.length > 512
    })
    readonly property bool dirty: nameField.text !== "" || modelField.text !== "" || selectedColumns.length > 0 || selectedTags.length > 0 || instructionsField.text !== "" || tagField.text !== ""
    signal finished(bool closeSidebar)
    signal saved(string name)
    onErrorChanged: if (error) Qt.callLater(scrollToEnd)

    function scrollToEnd() { scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height) }

    function start() {
        setDraft({})
        tagField.text = ""
        confirmDiscard = false
        error = ""
        outcome = null
        choices = { columns: [], tags: [], models: [] }
        modelField.search = ""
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
        modelPopup.close()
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
        tagField.text = ""
        confirmDiscard = false
        error = ""
        outcome = null
        finished(closeSidebar)
    }

    function addTag(value) {
        const tag = value.trim()
        if (tag && !selectedTags.includes(tag)) selectedTags = selectedTags.concat([tag])
        tagField.text = ""
    }

    function save() {
        if (busy || optionsProcess.running || confirmDiscard) return
        modelPopup.close()
        if (tagField.text.trim()) addTag(tagField.text)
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
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 6
            color: action.down ? Theme.Colors.ring : Theme.Colors.highlight
            border.color: action.activeFocus ? Theme.Colors.info : Theme.Colors.ring
        }
    }

    component Field: TextField {
        implicitHeight: 34
        color: Theme.Colors.foreground
        placeholderTextColor: Theme.Colors.muted
        font.family: Theme.Fonts.family
        font.pixelSize: 12
        background: Rectangle {
            radius: 6
            color: Theme.Colors.highlight
            border.color: parent.activeFocus ? Theme.Colors.info : Theme.Colors.ring
        }
    }

    component Choice: CheckBox {
        id: choice
        implicitHeight: 30
        spacing: 6
        indicator: Rectangle {
            x: choice.leftPadding
            y: (choice.height - height) / 2
            width: 16
            height: 16
            radius: 4
            color: choice.checked ? Theme.Colors.info : Theme.Colors.highlight
            border.color: choice.activeFocus ? Theme.Colors.info : Theme.Colors.ring
            Text { anchors.centerIn: parent; text: choice.checked ? "✓" : ""; color: Theme.Colors.background }
        }
        contentItem: Text {
            text: choice.text
            leftPadding: choice.indicator.width + choice.spacing
            verticalAlignment: Text.AlignVCenter
            color: Theme.Colors.foreground
            font.family: Theme.Fonts.family
            font.pixelSize: 12
        }
    }

    component Caption: Text {
        color: Theme.Colors.foreground
        font.family: Theme.Fonts.family
        font.pixelSize: 12
        wrapMode: Text.Wrap
        width: parent.width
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
            Item {
                id: modelField
                property alias text: modelInput.text
                property string search: ""
                readonly property var suggestions: root.choices.models.filter(value => value.toLowerCase().includes(search.toLowerCase()))
                width: parent.width
                height: 34
                onVisibleChanged: if (!visible) modelPopup.close()

                function choose(value) {
                    text = value
                    modelPopup.close()
                    modelInput.forceActiveFocus()
                }
                function step(direction) {
                    if (!modelPopup.opened) {
                        search = modelInput.text
                        modelPopup.open()
                    }
                    suggestionsList.currentIndex = Math.max(0, Math.min(suggestions.length - 1, suggestionsList.currentIndex + direction))
                }

                Field {
                    id: modelInput
                    anchors.fill: parent
                    rightPadding: 34
                    Accessible.name: "Model provider/id"
                    Accessible.role: Accessible.ComboBox
                    placeholderText: "Search or enter provider/id"
                    selectByMouse: true
                    onTextEdited: {
                        modelField.search = text
                        suggestionsList.currentIndex = -1
                        modelPopup.open()
                    }
                    Keys.onDownPressed: modelField.step(1)
                    Keys.onUpPressed: modelField.step(-1)
                    Keys.onEscapePressed: event => {
                        if (modelPopup.opened) modelPopup.close()
                        else event.accepted = false
                    }
                    Keys.onTabPressed: event => { modelPopup.close(); event.accepted = false }
                    Keys.onBacktabPressed: event => { modelPopup.close(); event.accepted = false }
                    onActiveFocusChanged: if (!activeFocus) modelPopup.close()
                    onAccepted: {
                        if (modelPopup.opened && suggestionsList.currentIndex >= 0)
                            modelField.choose(modelField.suggestions[suggestionsList.currentIndex])
                        else modelPopup.close()
                    }
                }
                ToolButton {
                    anchors.right: parent.right
                    width: 34
                    height: parent.height
                    Accessible.name: "Show model suggestions"
                    // Pointer presses must not steal focus: the input closes the list on focus loss, which would reopen it on click.
                    focusPolicy: Qt.TabFocus
                    contentItem: Text { text: "⌄"; color: Theme.Colors.muted; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    background: Rectangle { color: "transparent"; radius: 6; border.color: parent.activeFocus ? Theme.Colors.info : "transparent" }
                    onClicked: {
                        if (modelPopup.opened) modelPopup.close()
                        else {
                            modelField.search = ""
                            suggestionsList.currentIndex = -1
                            modelInput.forceActiveFocus()
                            modelPopup.open()
                        }
                    }
                }
                Popup {
                    id: modelPopup
                    closePolicy: Popup.CloseOnPressOutsideParent
                    y: modelField.height + 4
                    width: modelField.width
                    padding: 4
                    implicitHeight: Math.min(200, contentItem.implicitHeight + 8)
                    contentItem: ListView {
                        id: suggestionsList
                        clip: true
                        implicitHeight: contentHeight || 32
                        model: modelField.suggestions
                        currentIndex: -1
                        ScrollIndicator.vertical: ScrollIndicator {}
                        Text {
                            visible: modelField.suggestions.length === 0
                            anchors.centerIn: parent
                            text: "No suggestions · use provider/id"
                            color: Theme.Colors.muted
                            font.family: Theme.Fonts.family
                            font.pixelSize: 12
                        }
                        delegate: ItemDelegate {
                            required property int index
                            required property string modelData
                            width: suggestionsList.width
                            height: 32
                            highlighted: hovered || suggestionsList.currentIndex === index
                            contentItem: Text {
                                text: modelData
                                color: Theme.Colors.foreground
                                font.family: Theme.Fonts.family
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { radius: 4; color: parent.highlighted ? Theme.Colors.highlight : "transparent" }
                            onClicked: modelField.choose(modelData)
                        }
                    }
                    background: Rectangle {
                        radius: 8
                        color: Theme.Colors.background
                        border.color: Theme.Colors.ring
                    }
                }
            }
            Caption { text: "Pickup columns · empty means no pickup" }
            Flow {
                width: parent.width
                spacing: 4
                Repeater {
                    model: root.choices.columns
                    Choice {
                        required property string modelData
                        text: modelData
                        checked: root.selectedColumns.includes(modelData)
                        onClicked: root.selectedColumns = checked ? root.selectedColumns.concat([modelData]) : root.selectedColumns.filter(value => value !== modelData)
                    }
                }
            }
            Caption { text: "Required tags · optional" }
            Flow {
                width: parent.width
                spacing: 4
                Repeater {
                    model: root.selectedTags
                    Rectangle {
                        id: tagChip
                        required property string modelData
                        width: Math.min(fields.width, tagLabel.implicitWidth + removeTag.width + 16)
                        height: 28
                        radius: 6
                        color: Theme.Colors.highlight
                        border.color: Theme.Colors.edge
                        Text {
                            id: tagLabel
                            width: tagChip.width - removeTag.width - 16
                            elide: Text.ElideRight
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: tagChip.modelData
                            font.family: Theme.Fonts.family
                            font.pixelSize: 12
                            color: Theme.Colors.foreground
                        }
                        ToolButton {
                            id: removeTag
                            anchors.right: parent.right
                            width: 28
                            height: parent.height
                            text: "×"
                            Accessible.name: "Remove tag " + tagChip.modelData
                            contentItem: Text { text: removeTag.text; color: removeTag.hovered ? Theme.Colors.foreground : Theme.Colors.muted; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                            background: Rectangle { radius: 6; color: "transparent"; border.color: removeTag.activeFocus ? Theme.Colors.info : "transparent" }
                            onClicked: root.selectedTags = root.selectedTags.filter(value => value !== tagChip.modelData)
                        }
                    }
                }
            }
            RowLayout {
                width: parent.width
                Field { id: tagField; Accessible.name: "Required tag"; Layout.fillWidth: true; placeholderText: "Existing or new tag"; selectByMouse: true; onAccepted: root.addTag(text) }
                Action { text: "Add"; onClicked: root.addTag(tagField.text) }
            }
            Flow {
                width: parent.width
                spacing: 4
                Repeater {
                    model: root.choices.tags.filter(value => !root.selectedTags.includes(value) && value.toLowerCase().includes(tagField.text.toLowerCase())).slice(0, 6)
                    Action { required property string modelData; text: modelData; onClicked: root.addTag(modelData) }
                }
            }
            Caption { text: "Instructions · optional" }
            ScrollView {
                id: instructionsScroll
                width: parent.width
                height: 140
                contentWidth: availableWidth
                clip: true
                background: Rectangle { color: Theme.Colors.highlight; radius: 6; border.color: instructionsField.activeFocus ? Theme.Colors.info : Theme.Colors.ring }
                TextArea {
                    id: instructionsField
                    Accessible.name: "Job instructions"
                    width: instructionsScroll.availableWidth
                    placeholderText: "What should this job do?"
                    placeholderTextColor: Theme.Colors.muted
                    font.family: Theme.Fonts.family
                    font.pixelSize: 12
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    background: null
                    color: Theme.Colors.foreground
                }
            }
            Caption { visible: root.error !== ""; text: root.error; color: Theme.Colors.error }
            Caption { visible: root.busy; text: "Saving and reloading mei…" }
            Column {
                width: parent.width
                spacing: 8
                visible: root.confirmDiscard
                Caption { text: "Discard this unsaved job?"; color: Theme.Colors.warning }
                Row {
                    spacing: 8
                    Action { text: "Continue editing"; onClicked: root.confirmDiscard = false }
                    Action { text: "Discard changes"; onClicked: root.discard() }
                }
            }
            Row {
                visible: !root.confirmDiscard
                spacing: 8
                Action { text: "Save job"; enabled: !optionsProcess.running; onClicked: root.save() }
                Action { text: "Cancel"; onClicked: root.requestLeave(false) }
            }
        }
    }
}
