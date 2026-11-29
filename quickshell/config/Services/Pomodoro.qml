pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property var phases: ({
        focus: { label: "Focus", minutes: 25 },
        shortBreak: { label: "Short break", minutes: 5 },
        longBreak: { label: "Long break", minutes: 15 }
    })
    readonly property int sessionsPerRound: 4

    readonly property string phase: phases[saved.phase] ? saved.phase : "focus"
    readonly property string label: phases[phase].label
    readonly property int duration: phases[phase].minutes * 60 * 1000
    readonly property bool running: saved.endsAt > 0
    readonly property bool paused: !running && saved.remaining > 0
    readonly property bool hasSession: running || paused
    readonly property int completed: saved.completed % sessionsPerRound
    property real now: Date.now()
    readonly property real remaining: running ? Math.max(0, saved.endsAt - now)
        : saved.remaining > 0 ? Math.min(saved.remaining, duration) : duration
    readonly property real progress: 1 - remaining / duration

    function format(ms) {
        const seconds = Math.ceil(ms / 1000)
        return String(Math.floor(seconds / 60)).padStart(2, "0") + ":" + String(seconds % 60).padStart(2, "0")
    }

    function start() {
        if (running)
            return
        now = Date.now()
        saved.endsAt = now + remaining
        saved.remaining = 0
    }

    function pause() {
        if (!running)
            return
        now = Date.now()
        saved.remaining = remaining
        saved.endsAt = 0
    }

    function toggle() {
        running ? pause() : start()
    }

    function reset() {
        select("focus")
        saved.completed = 0
    }

    function select(name) {
        if (!phases[name])
            return
        saved.endsAt = 0
        saved.remaining = 0
        saved.phase = name
    }

    function skip() {
        advance(false)
    }

    function advance(finished) {
        if (phase === "focus") {
            if (finished)
                saved.completed++
            const round = finished && saved.completed % sessionsPerRound === 0
            select(round ? "longBreak" : "shortBreak")
        } else {
            if (phase === "longBreak")
                saved.completed = 0
            select("focus")
        }
    }

    function finish() {
        const ended = phase
        advance(true)
        const body = ended === "focus" ? label + " for " + phases[phase].minutes + " minutes"
            : "Next: " + phases.focus.minutes + " minutes of focus"
        Quickshell.execDetached(["notify-send", "--app-name=Pomodoro",
            ended === "focus" ? "Focus done" : "Break over", body])
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.running
        triggeredOnStart: true
        onTriggered: {
            root.now = Date.now()
            if (root.remaining <= 0)
                root.finish()
        }
    }

    IpcHandler {
        target: "pomodoro"
        function start(): void { root.start() }
        function pause(): void { root.pause() }
        function toggle(): void { root.toggle() }
        function reset(): void { root.reset() }
        function skip(): void { root.skip() }
        function state(): string {
            return JSON.stringify({ phase: root.phase, running: root.running, paused: root.paused,
                remainingSeconds: Math.round(root.remaining / 1000), completed: root.completed })
        }
    }

    FileView {
        path: Quickshell.statePath("pomodoro.json")
        blockLoading: true
        blockWrites: true
        watchChanges: false
        printErrors: false
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: saved
            property string phase: "focus"
            property real endsAt: 0
            property real remaining: 0
            property int completed: 0
        }
    }
}
