import QtQuick
import "../Services" as Services
import "../Theme" as Theme

Item {
    id: root

    signal closeRequested()
    readonly property var timer: Services.Pomodoro

    width: 200
    height: content.implicitHeight + 32

    Column {
        id: content
        x: 20
        y: 16
        width: parent.width - 40
        spacing: 4

        Text {
            text: root.timer.label + (root.timer.paused ? " · Paused" : "")
            color: Theme.Colors.muted
            font.family: Theme.Fonts.family
            font.pixelSize: 13
        }
        Text {
            text: root.timer.format(root.timer.remaining)
            color: Theme.Colors.foreground
            font.family: Theme.Fonts.family
            font.pixelSize: 30
            font.features: ({ "tnum": 1 })
        }
        Column {
            x: -8
            width: parent.width + 16
            topPadding: 6
            spacing: 2

            PomodoroButton {
                width: parent.width
                padding: 8
                icon: root.timer.running ? "pause" : "play"
                label: root.timer.running ? "Pause" : "Resume"
                onClicked: {
                    root.timer.toggle()
                    root.closeRequested()
                }
            }
            PomodoroButton {
                width: parent.width
                padding: 8
                icon: "next"
                label: root.timer.phase === "focus" ? "Skip to break" : "Skip to focus"
                onClicked: root.timer.skip()
            }
        }
    }
}
