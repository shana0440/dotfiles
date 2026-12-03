import QtQuick
import Quickshell
import Quickshell.Io
import "../Components" as Components
import "../Theme" as Theme

Item {
    id: root

    required property real edge
    required property real centerX
    required property real centerY
    required property real halfWidth
    required property real halfHeight
    required property real radius
    required property real neckCenterY
    required property real neckHalfHeight
    required property real neckBlend
    property real clearness: Theme.Colors.clearness
    readonly property real padding: 28
    readonly property real wallDepth: 24
    readonly property bool shaded: shaderFile !== "" && goo.status !== ShaderEffect.Error
        && GraphicsInfo.api !== GraphicsInfo.Unknown && GraphicsInfo.api !== GraphicsInfo.Software
        && GraphicsInfo.api !== GraphicsInfo.Null
    readonly property string shaderFile: shaderPath.text().trim()
    readonly property real boxTop: Math.min(centerY - halfHeight, neckCenterY - neckHalfHeight - neckBlend) - padding
    readonly property real boxBottom: Math.max(centerY + halfHeight, neckCenterY + neckHalfHeight + neckBlend) + padding
    readonly property real boxLeft: centerX - halfWidth - padding

    ShaderEffect {
        id: goo

        x: root.boxLeft
        y: root.boxTop
        width: root.edge + root.wallDepth + 2 - x
        height: root.boxBottom - root.boxTop
        visible: root.shaded

        property vector2d resolution: Qt.vector2d(width, height)
        property color fillColor: Theme.Colors.surfaceFill(root.clearness)
        property color ringColor: Theme.Colors.surfaceEdge(root.clearness)
        property color shadowColor: Theme.Colors.surfaceShadow(root.clearness)
        property vector4d drop: Qt.vector4d(root.centerX - x, root.centerY - y, root.halfWidth, root.halfHeight)
        property real dropRadius: root.radius
        property vector4d wall: Qt.vector4d(root.edge + root.wallDepth / 2 + 2 - x, root.neckCenterY - y,
            root.wallDepth / 2, root.neckHalfHeight)
        property real neckBlend: root.neckBlend

        fragmentShader: root.shaderFile ? "file://" + root.shaderFile.split("/").map(encodeURIComponent).join("/") : ""
    }

    Components.Surface {
        visible: !root.shaded && root.halfWidth > 0
        x: root.centerX - root.halfWidth
        y: root.centerY - root.halfHeight
        width: root.halfWidth * 2
        height: root.halfHeight * 2
        radius: root.radius
        clearness: root.clearness
    }

    FileView {
        id: shaderPath
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/quickshell-shaders/water-drop"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
}
