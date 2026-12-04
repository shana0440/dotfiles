import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../Theme" as Theme

Column {
    id: root

    property var tags: []
    property var selected: []
    property alias pending: tagField.text
    property string accessibleName: "Required tag"
    width: parent.width
    spacing: 8

    function add(value) {
        const tag = value.trim()
        if (tag && !selected.includes(tag)) selected = selected.concat([tag])
        tagField.text = ""
    }
    function commit() { if (tagField.text.trim()) add(tagField.text) }

    Flow {
        width: parent.width
        spacing: 4
        Repeater {
            model: root.selected
            Rectangle {
                id: tagChip
                required property string modelData
                width: Math.min(root.width, tagLabel.implicitWidth + removeTag.width + 16)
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
                    onClicked: root.selected = root.selected.filter(value => value !== tagChip.modelData)
                }
            }
        }
    }
    RowLayout {
        width: parent.width
        Field { id: tagField; Accessible.name: root.accessibleName; Layout.fillWidth: true; placeholderText: "Existing or new tag"; selectByMouse: true; onAccepted: root.add(text) }
        ActionButton { text: "Add"; onClicked: root.add(tagField.text) }
    }
    Flow {
        width: parent.width
        spacing: 4
        Repeater {
            model: root.tags.filter(value => !root.selected.includes(value) && value.toLowerCase().includes(tagField.text.toLowerCase())).slice(0, 6)
            ActionButton { required property string modelData; text: modelData; onClicked: root.add(modelData) }
        }
    }
}
