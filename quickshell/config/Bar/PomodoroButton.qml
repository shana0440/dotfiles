import QtQuick
import "../Components" as Components
import "../Theme" as Theme

Rectangle {
    id: root

    required property string label
    required property string icon
    property string actionName: label
    property int padding: 12
    signal clicked()

    implicitWidth: caption.implicitWidth + 2 * padding
    implicitHeight: 30
    radius: 8
    color: mouse.containsMouse || activeFocus ? Theme.Colors.highlight : Theme.Colors.transparent
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: actionName
    Accessible.onPressAction: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onSpacePressed: clicked()

    Row {
        id: caption
        anchors.left: parent.left
        anchors.leftMargin: root.padding
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Components.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            action: root.icon
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: Theme.Colors.foreground
            font.family: Theme.Fonts.family
            font.weight: Theme.Fonts.weight
            font.pixelSize: 14
            font.features: ({ "tnum": 1 })
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
