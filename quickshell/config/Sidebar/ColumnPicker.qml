import QtQuick

Flow {
    id: root

    property var columns: []
    property var selected: []
    width: parent.width
    spacing: 4

    Repeater {
        model: root.columns
        Choice {
            required property string modelData
            text: modelData
            checked: root.selected.includes(modelData)
            onClicked: root.selected = checked ? root.selected.concat([modelData]) : root.selected.filter(value => value !== modelData)
        }
    }
}
