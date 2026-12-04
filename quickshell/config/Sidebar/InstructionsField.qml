import QtQuick
import QtQuick.Controls
import "../Theme" as Theme

ScrollView {
    id: root

    property alias text: area.text
    property alias placeholderText: area.placeholderText
    property string accessibleName: "Instructions"
    width: parent.width
    height: 140
    contentWidth: availableWidth
    clip: true
    background: Rectangle { color: Theme.Colors.highlight; radius: 6; border.color: area.activeFocus ? Theme.Colors.info : Theme.Colors.ring }

    TextArea {
        id: area
        Accessible.name: root.accessibleName
        width: root.availableWidth
        placeholderTextColor: Theme.Colors.muted
        font.family: Theme.Fonts.family
        font.pixelSize: 12
        wrapMode: TextEdit.Wrap
        selectByMouse: true
        background: null
        color: Theme.Colors.foreground
    }
}
