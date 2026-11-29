import QtQuick

QtObject {
    id: root

    required property Island host
    property list<Item> members
    readonly property int pressWindow: 500
    readonly property real absorbDelayPerPixel: 0.15
    readonly property int absorbDelay: 20
    readonly property int splitStagger: 40
    property Item pressed: null
    property real pressedAt: 0
    readonly property var satellites: Array.from(members).filter(member => member !== host && member.merged !== undefined)

    function origin() {
        return pressed && Date.now() - pressedAt < pressWindow ? pressed : host
    }

    function visualRect(item) {
        return item.mapToItem(host.parent, 0, 0, item.width, item.height)
    }

    function centerOf(item) {
        const rect = visualRect(item)
        return rect.x + rect.width / 2
    }

    function span() {
        const rects = [host, ...satellites.filter(member => member.visible)].map(visualRect)
        const left = Math.min(...rects.map(rect => rect.x))
        const right = Math.max(...rects.map(rect => rect.x + rect.width))
        return Qt.rect(left, 0, right - left, 0)
    }

    function fuse() {
        const from = origin()
        const fused = span()
        for (const member of satellites)
            member.pin()
        host.fuseFrom(from, fused)
    }

    function scheduleMerge() {
        const merging = host.satellitesMerged
        const center = centerOf(merging ? origin() : host)
        const ordered = satellites.slice().sort((a, b) => Math.abs(centerOf(a) - center) - Math.abs(centerOf(b) - center))
        ordered.forEach((member, rank) => member.mergeAfter(merging,
            merging ? absorbDelay + Math.abs(centerOf(member) - center) * absorbDelayPerPixel : rank * splitStagger))
    }

    readonly property Component pressWatcher: Component {
        MouseArea {
            required property Item member
            anchors.fill: parent
            z: 1000
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                root.pressed = member
                root.pressedAt = Date.now()
                mouse.accepted = false
            }
        }
    }

    readonly property Connections hostWatcher: Connections {
        target: root.host
        function onExpandedChanged() {
            if (root.host.expanded)
                Qt.callLater(root.fuse)
        }
        function onSatellitesMergedChanged() {
            root.scheduleMerge()
        }
    }

    Component.onCompleted: {
        for (const member of members)
            pressWatcher.createObject(member, { member })
        for (const member of satellites)
            member.merged = host.satellitesMerged
    }
}
