import QtQuick
import QtQuick.Controls
import "../Theme" as Theme

TextField {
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
