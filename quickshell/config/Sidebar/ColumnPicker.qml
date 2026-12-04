import QtQuick

Flow {
    id: root

    property var columns: []
    property var selected: []
    property bool showRetired: false
    width: parent.width
    spacing: 4

    Repeater {
        model: root.showRetired ? root.columns.concat(root.selected.filter(value => !root.columns.includes(value))) : root.columns
        Choice {
            required property string modelData
            text: root.columns.includes(modelData) ? modelData : modelData + " · no longer a pickup column"
            checked: root.selected.includes(modelData)
            onClicked: root.selected = checked ? root.selected.concat([modelData]) : root.selected.filter(value => value !== modelData)
        }
    }
}
