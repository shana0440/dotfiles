import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property bool locked: false
    property bool on: false
    readonly property int interval: 5 * 60 * 1000
    property double nextChangeAt: 0
    property bool dueAfterUnlock: false
    property var library: []
    property var shown: []
    property string current: ""
    property string changingTo: ""
    property string error: ""
    readonly property var remaining: library.filter(path => !shown.includes(path) && path !== current)
    readonly property string stateDirectory: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/wallpaper"

    function turnOn() { setOn(true) }
    function turnOff() { setOn(false) }
    function toggle() { setOn(!on) }
    function setOn(value) {
        if (on === value) return
        on = value
        saved.setText(value ? "on\n" : "off\n")
        restartTimer()
    }
    function restartTimer() {
        dueAfterUnlock = false
        if (on) {
            countdown.restart()
            nextChangeAt = Date.now() + interval
        } else {
            countdown.stop()
            nextChangeAt = 0
        }
    }
    function next() {
        if (!on || library_.running || setter.running) return
        library_.changeAfterLoad = true
        library_.running = true
    }
    function changeToNext() {
        if (!on) return
        if (library.length < 2) { restartTimer(); return }
        if (!remaining.length) shown = []
        const pool = remaining
        changingTo = pool[Math.floor(Math.random() * pool.length)]
        setter.running = true
    }
    function markShown(path) {
        if (!path || shown.includes(path)) return
        shown = shown.concat([path])
    }

    FileView {
        id: saved
        path: root.stateDirectory + "/shuffle"
        printErrors: false
        onLoaded: {
            root.on = text().trim() === "on"
            root.restartTimer()
        }
    }
    Process {
        running: true
        command: ["mkdir", "-p", root.stateDirectory]
        onExited: currentFile.path = root.stateDirectory + "/current"
    }
    FileView {
        id: currentFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const path = text().trim()
            if (path === root.current) return
            root.current = path
            root.markShown(path)
            root.restartTimer()
        }
    }
    Timer {
        id: countdown
        interval: root.interval
        onTriggered: {
            if (root.locked) root.dueAfterUnlock = true
            else root.next()
        }
    }
    onLockedChanged: if (!locked && dueAfterUnlock) {
        dueAfterUnlock = false
        next()
    }

    Process {
        id: library_
        property bool changeAfterLoad: false
        command: ["wallpaper-library"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.library = JSON.parse(text).items.map(item => item.path)
                    root.shown = root.shown.filter(path => root.library.includes(path))
                } catch (_) { root.error = "Could not read the wallpaper library" }
            }
        }
        onExited: code => {
            if (code !== 0) root.error = "Could not load wallpapers"
            if (changeAfterLoad) root.changeToNext()
            changeAfterLoad = false
        }
    }
    Process {
        id: setter
        command: ["wallpaper-set", root.changingTo]
        stderr: StdioCollector { id: setError }
        onExited: code => {
            root.markShown(root.changingTo)
            if (code === 0) root.current = root.changingTo
            root.error = code === 0 ? "" : (setError.text.trim() || "Wallpaper change failed") + ": " + root.changingTo
            root.restartTimer()
        }
    }

    IpcHandler {
        target: "wallpaperShuffle"
        function on(): void { root.turnOn() }
        function off(): void { root.turnOff() }
        function toggle(): void { root.toggle() }
        function next(): void { root.next() }
        function state(): string {
            return JSON.stringify({on: root.on, nextChangeAt: root.nextChangeAt ? new Date(root.nextChangeAt).toISOString() : "",
                deckRemaining: root.remaining.length, current: root.current,
                changing: setter.running ? root.changingTo : "", error: root.error})
        }
    }
}
