import QtQuick
import "../Theme" as Theme

Surface {
    id: root

    property list<Item> views
    property Item activeView: null
    property Item overflowView: null
    property int alignment: Qt.AlignHCenter
    property real targetRadius: Math.min(16, targetHeight / 2)
    readonly property real targetWidth: activeView ? activeView.width : 0
    readonly property real targetHeight: activeView ? activeView.height : 0
    readonly property bool moving: widthSpring.moving || heightSpring.moving

    width: widthSpring.value
    height: heightSpring.value
    radius: Math.min(radiusSpring.value, height / 2)

    function moveTo(spring, target, anticipate) {
        const delta = target - spring.to
        const opening = delta > 0
        spring.stiffness = opening ? Theme.Motion.morphStiffness : Theme.Motion.closeStiffness
        spring.damping = opening ? Theme.Motion.morphDamping : Theme.Motion.closeDamping
        spring.to = target
        if (anticipate && Math.abs(delta) > 24)
            spring.impulse(opening ? Theme.Motion.anticipation : Theme.Motion.swell)
    }

    function kick(sideways, down) {
        shakeSpring.impulse(sideways)
        nudgeSpring.impulse(down)
    }
    readonly property real anchorBias: alignment === Qt.AlignRight ? -0.5 : alignment === Qt.AlignLeft ? 0.5 : 0
    property bool steering: false
    property Item heldView: null
    property Item previousView: null
    property Item currentView: null
    readonly property bool fusing: fuseStage.running

    readonly property real alignFactor: alignment === Qt.AlignRight ? 1 : alignment === Qt.AlignLeft ? 0 : 0.5
    property real heldLeft: 0

    function viewLeft(view) {
        return x + shift.x + (width - view.width) * alignFactor
    }

    function restingCenter(targetWidth) {
        return x + width / 2 + (targetWidth - width) * anchorBias
    }

    function fuseFrom(item, span) {
        const from = item.mapToItem(parent, 0, 0, item.width, item.height)
        if (previousView)
            heldLeft = viewLeft(previousView)
        heldView = previousView
        centerSpring.to = from.x + from.width / 2
        centerSpring.snap()
        steering = true
        widthSpring.jump(from.width)
        heightSpring.jump(from.height)
        widthSpring.stiffness = 900
        widthSpring.damping = 54
        widthSpring.to = span.width
        heightSpring.to = from.height
        centerSpring.to = span.x + span.width / 2
        fuseStage.restart()
    }

    function settleSteering() {
        if (!centerSpring.moving && !widthSpring.moving && !fusing)
            steering = false
    }

    function expandAfterFuse() {
        heldView = null
        moveTo(widthSpring, targetWidth, false)
        moveTo(heightSpring, targetHeight, false)
        for (const spring of [widthSpring, heightSpring]) {
            spring.stiffness = 600
            spring.damping = 46
        }
        centerSpring.to = restingCenter(targetWidth)
        settleSteering()
    }

    onActiveViewChanged: {
        previousView = currentView
        currentView = activeView
    }

    Timer {
        id: fuseStage
        interval: 80
        onTriggered: root.expandAfterFuse()
    }

    readonly property point shift: Qt.point(shakeSpring.value + (steering ? centerSpring.value - (x + width / 2) : 0),
        nudgeSpring.value)
    transform: Translate { x: root.shift.x; y: root.shift.y }

    onTargetWidthChanged: {
        if (fusing)
            return
        moveTo(widthSpring, targetWidth, true)
        if (steering)
            centerSpring.to = restingCenter(targetWidth)
    }
    onTargetHeightChanged: if (!fusing) moveTo(heightSpring, targetHeight, false)
    Component.onCompleted: {
        currentView = activeView
        widthSpring.to = targetWidth
        heightSpring.to = targetHeight
        widthSpring.snap()
        heightSpring.snap()
    }

    Spring {
        id: widthSpring
        onMovingChanged: root.settleSteering()
    }
    Spring { id: heightSpring }
    Spring { id: shakeSpring; stiffness: 520; damping: 13 }
    Spring {
        id: centerSpring
        stiffness: 900
        damping: 54
        onMovingChanged: root.settleSteering()
    }
    Spring {
        id: nudgeSpring
        stiffness: Theme.Motion.enterStiffness
        damping: Theme.Motion.enterDamping
    }
    Spring {
        id: radiusSpring
        to: root.targetRadius
        stiffness: Theme.Motion.morphStiffness
        damping: Theme.Motion.morphDamping
    }

    Item {
        anchors.fill: parent
        clip: root.activeView !== root.overflowView

        ViewStack {
            width: parent.width
            height: parent.height
            views: root.views
            activeView: root.heldView ?? root.activeView
            alignment: root.alignment
            transform: Translate { x: root.heldView ? root.heldLeft - root.viewLeft(root.heldView) : 0 }
        }
    }
}
