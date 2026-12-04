import QtQuick
import Quickshell.Io

Process {
    id: root

    signal replied(var reply)
    signal refused(string error, string reason)

    function run(args) {
        if (running) return false
        command = ["mei"].concat(args, ["--json"])
        running = true
        return true
    }

    stdout: StdioCollector { id: output }
    stderr: StdioCollector { id: errors }
    onExited: exitCode => {
        if (exitCode === 0) {
            let reply
            try {
                reply = JSON.parse(output.text)
            } catch (failure) {
                root.refused("mei gave an unreadable reply: " + failure.message, "")
                return
            }
            root.replied(reply)
            return
        }
        const last = errors.text.trim().split("\n").pop() ?? ""
        try {
            const reply = JSON.parse(last)
            root.refused(reply.error, reply.reason ?? "")
        } catch (failure) {
            root.refused(last || "mei exited with status " + exitCode, "")
        }
    }
}
