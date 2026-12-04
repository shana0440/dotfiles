import QtQuick
import QtQuick.Controls
import "../Theme" as Theme

CheckBox {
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
