import QtQuick
import QtQuick.Controls
import "../Theme" as Theme

Item {
    id: root

    property alias text: input.text
    property var models: []
    property string search: ""
    readonly property bool suggestionsOpen: popup.opened
    readonly property var suggestions: models.filter(value => value.toLowerCase().includes(search.toLowerCase()))
    width: parent.width
    height: 34
    onVisibleChanged: if (!visible) popup.close()

    function close() { popup.close() }
    function reset() { search = "" }
    function focusInput() { input.forceActiveFocus() }
    function choose(value) {
        text = value
        popup.close()
        input.forceActiveFocus()
    }
    function step(direction) {
        if (!popup.opened) {
            search = input.text
            popup.open()
        }
        list.currentIndex = Math.max(0, Math.min(suggestions.length - 1, list.currentIndex + direction))
    }

    Field {
        id: input
        anchors.fill: parent
        rightPadding: 34
        Accessible.name: "Model provider/id"
        Accessible.role: Accessible.ComboBox
        placeholderText: "Search or enter provider/id"
        selectByMouse: true
        onTextEdited: {
            root.search = text
            list.currentIndex = -1
            popup.open()
        }
        Keys.onDownPressed: root.step(1)
        Keys.onUpPressed: root.step(-1)
        Keys.onEscapePressed: event => {
            if (popup.opened) popup.close()
            else event.accepted = false
        }
        Keys.onTabPressed: event => { popup.close(); event.accepted = false }
        Keys.onBacktabPressed: event => { popup.close(); event.accepted = false }
        onActiveFocusChanged: if (!activeFocus) popup.close()
        onAccepted: {
            if (popup.opened && list.currentIndex >= 0)
                root.choose(root.suggestions[list.currentIndex])
            else popup.close()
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
            if (popup.opened) popup.close()
            else {
                root.search = ""
                list.currentIndex = -1
                input.forceActiveFocus()
                popup.open()
            }
        }
    }
    Popup {
        id: popup
        closePolicy: Popup.CloseOnPressOutsideParent
        y: root.height + 4
        width: root.width
        padding: 4
        implicitHeight: Math.min(200, contentItem.implicitHeight + 8)
        contentItem: ListView {
            id: list
            clip: true
            implicitHeight: contentHeight || 32
            model: root.suggestions
            currentIndex: -1
            ScrollIndicator.vertical: ScrollIndicator {}
            Text {
                visible: root.suggestions.length === 0
                anchors.centerIn: parent
                text: "No suggestions · use provider/id"
                color: Theme.Colors.muted
                font.family: Theme.Fonts.family
                font.pixelSize: 12
            }
            delegate: ItemDelegate {
                required property int index
                required property string modelData
                width: list.width
                height: 32
                highlighted: hovered || list.currentIndex === index
                contentItem: Text {
                    text: modelData
                    color: Theme.Colors.foreground
                    font.family: Theme.Fonts.family
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle { radius: 4; color: parent.highlighted ? Theme.Colors.highlight : "transparent" }
                onClicked: root.choose(modelData)
            }
        }
        background: Rectangle {
            radius: 8
            color: Theme.Colors.background
            border.color: Theme.Colors.ring
        }
    }
}
