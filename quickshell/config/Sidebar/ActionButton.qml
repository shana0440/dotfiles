import QtQuick
import QtQuick.Controls
import "../Theme" as Theme

Button {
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
