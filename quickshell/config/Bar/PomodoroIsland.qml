import QtQuick
import "../Components" as Components
import "../Services" as Services

Components.MergeableCircle {
    id: root

    signal controlsRequested()
    readonly property var timer: Services.Pomodoro

    width: summary.implicitWidth

    PomodoroButton {
        id: summary
        anchors.fill: parent
        radius: height / 2
        icon: root.timer.paused ? "pause" : "timer"
        label: root.timer.hasSession ? root.timer.format(root.timer.remaining)
            : root.timer.phase === "focus" ? "Focus" : "Take a break"
        actionName: root.timer.hasSession ? "Timer controls, " + label + " remaining"
            : root.timer.phase === "focus" ? "Start focus" : "Start " + root.timer.label.toLowerCase()
        onClicked: {
            if (root.timer.hasSession)
                root.controlsRequested()
            else
                root.timer.start()
        }
    }
}
