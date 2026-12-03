pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var jobs: []
    property var workers: []
    property string error: ""
    property date checkedAt: new Date(0)
    readonly property bool loading: snapshot.running
    readonly property bool loaded: checkedAt.getTime() > 0

    function refresh() {
        if (!snapshot.running)
            snapshot.running = true
    }

    function apply(output) {
        const data = JSON.parse(output)
        jobs = data.jobs
        workers = data.workers
        error = data.error
    }

    Process {
        id: snapshot
        command: ["mei-team-snapshot"]
        stdout: StdioCollector { id: output }
        stderr: StdioCollector { id: errors }
        onExited: exitCode => {
            root.checkedAt = new Date()
            if (exitCode !== 0) {
                root.error = errors.text.trim().split("\n").pop() || "mei-team-snapshot failed"
                return
            }
            try {
                root.apply(output.text)
            } catch (parseError) {
                root.error = "Unreadable team snapshot"
            }
        }
    }
}
