import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property string source: ""
    readonly property string url: source.startsWith("file:") || source.startsWith("/") ? cachedUrl : source
    property string cachedUrl: ""
    property string error: ""
    property var request: null

    function load() {
        if (request) request.destroy()
        request = null
        cachedUrl = ""
        error = ""
        if (source && (source.startsWith("file:") || source.startsWith("/")))
            request = loader.createObject(root, { imageSource: source })
    }

    onSourceChanged: Qt.callLater(load)
    Component.onCompleted: Qt.callLater(load)

    property Component loader: Component {
        Process {
            id: job
            required property string imageSource
            command: ["python3", Quickshell.shellPath("Services/cache_image.py"), imageSource]
            running: true
            stdout: SplitParser {
                onRead: data => {
                    if (root.source === job.imageSource && data.trim())
                        root.cachedUrl = data.trim()
                }
            }
            stderr: StdioCollector { id: errors }
            onExited: code => {
                if (root.source === imageSource && code !== 0)
                    root.error = errors.text.trim() || "Could not load image"
                if (root.request === job) root.request = null
                destroy()
            }
        }
    }
}
