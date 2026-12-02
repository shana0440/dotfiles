import QtQuick
import QtQuick.Shapes
import "../Theme" as Theme

Item {
    id: cat

    readonly property real drawingScale: 0.32
    readonly property real sitLine: 72
    property real facing: 1
    property real squash: 1
    property real spin: 0
    property real lid: 1
    property bool tailUp: false
    property bool thinking: false

    width: 380 * drawingScale
    height: 235 * drawingScale

    Item {
        anchors.fill: parent
        transform: [
            Scale { origin.x: cat.width / 2; xScale: cat.facing },
            Scale { origin.x: cat.width / 2; origin.y: cat.sitLine; yScale: cat.squash; xScale: 2 - cat.squash },
            Rotation { origin.x: cat.width / 2; origin.y: cat.sitLine * 0.75; angle: cat.spin }
        ]

        Item {
            width: 380
            height: 235
            scale: cat.drawingScale
            transformOrigin: Item.TopLeft

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: Theme.Colors.background
                    strokeWidth: 20
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathSvg { path: cat.tailUp ? "M 80 222 Q 45 186 26 176" : "M 80 222 Q 45 200 20 210" }
                }
                ShapePath {
                    strokeWidth: -1
                    fillColor: Theme.Colors.background
                    PathSvg { path: "M 52 180 A 160 112 0 1 1 372 180 A 160 112 0 1 1 52 180 Z" }
                }
                ShapePath {
                    strokeWidth: -1
                    fillColor: Theme.Colors.background
                    PathSvg { path: "M 100 104 L 120 34 Q 128 10 148 24 L 204 74 Z" }
                }
                ShapePath {
                    strokeWidth: -1
                    fillColor: Theme.Colors.background
                    PathSvg { path: "M 226 72 L 278 28 Q 298 12 304 36 L 322 108 Z" }
                }
            }

            Row {
                x: cat.thinking ? 210 : 194
                y: cat.thinking ? 112 : 128
                spacing: 50
                Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Repeater {
                    model: 2
                    Rectangle {
                        width: 24
                        height: cat.thinking ? 30 : 46
                        radius: 12
                        Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        color: "#ffffff"
                        transform: Scale { origin.y: height / 2; yScale: cat.lid }
                    }
                }
            }

            Item {
                id: thought
                opacity: cat.thinking ? 1 : 0
                scale: cat.thinking ? 1 : 0.6
                transformOrigin: Item.BottomLeft
                Behavior on opacity { NumberAnimation { duration: 200 } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }

                Rectangle { x: 306; y: -8; width: 20; height: 20; radius: 10; color: Theme.Colors.foreground }
                Rectangle { x: 326; y: -44; width: 30; height: 30; radius: 15; color: Theme.Colors.foreground }

                Rectangle {
                    x: 300
                    y: -146
                    width: 160
                    height: 92
                    radius: 46
                    color: Theme.Colors.foreground

                    Row {
                        anchors.centerIn: parent
                        spacing: 14

                        Repeater {
                            model: 3
                            Rectangle {
                                id: dot
                                required property int index
                                width: 22
                                height: 22
                                radius: 11
                                color: Theme.Colors.background
                                opacity: 0.3

                                SequentialAnimation on opacity {
                                    running: cat.thinking
                                    loops: Animation.Infinite
                                    PauseAnimation { duration: dot.index * 180 }
                                    NumberAnimation { to: 1; duration: 240 }
                                    NumberAnimation { to: 0.3; duration: 360 }
                                    PauseAnimation { duration: (2 - dot.index) * 180 + 300 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
