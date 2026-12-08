pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Hyprland
import Quickshell.Wayland

Singleton {
    id: root

    readonly property var notifications: server.trackedNotifications.values
    readonly property int count: notifications.length
    readonly property var question: notifications.filter(awaitsAnswer).pop() ?? null
    property var preview: null
    property bool previewClosing: false
    readonly property bool previewVisible: preview !== null || previewClosing
    property int previewCount: 1
    property int previewDuration: 0
    property bool previewPaused: false
    signal previewRestarted()
    signal previewRepeated()
    signal received()
    signal actionInvoked()
    property bool focusBlocked: false
    property var pendingSender: []
    property var afterFocusReturns: []
    property bool doNotDisturb: false
    property bool soundEnabled: true
    property bool held: false
    property bool listShown: false
    property var waiting: null
    property real waitingSince: 0
    readonly property int waitingExpiresMs: 30000

    onDoNotDisturbChanged: savedSettings.doNotDisturb = doNotDisturb
    onSoundEnabledChanged: savedSettings.soundEnabled = soundEnabled
    onListShownChanged: if (listShown) waiting = null
    onHeldChanged: {
        if (!held && waiting === null && preview === null && question !== null)
            present(question, true)
        if (held || waiting === null)
            return
        const notification = waiting
        waiting = null
        if (isSticky(notification) || Date.now() - waitingSince < waitingExpiresMs)
            present(notification)
    }

    function awaitsAnswer(notification) {
        return notification.expireTimeout === 0 && notification.actions.length > 0
    }

    function isSticky(notification) {
        return notification.expireTimeout === 0 || notification.urgency === NotificationUrgency.Critical
    }

    function present(notification, quietly = false) {
        const repeat = !previewClosing && samePreview(preview, notification)
        previewCount = repeat ? previewCount + 1 : 1
        preview = notification
        closeTimer.stop()
        previewClosing = false
        previewPaused = false
        previewTimer.stop()
        const sticky = isSticky(notification)
        previewDuration = sticky ? 0 : notification.expireTimeout > 0 ? notification.expireTimeout : 5000
        if (!sticky) {
            previewTimer.remaining = previewDuration
            previewTimer.resume()
        }
        if (!quietly)
            playSound(notification)
        received()
        previewRestarted()
        if (repeat)
            previewRepeated()
    }

    function playSound(notification) {
        if (!soundEnabled || chime.running || (doNotDisturb && notification.urgency !== NotificationUrgency.Critical))
            return
        const sound = Quickshell.shellPath("Sounds/" + statusOf(notification) + ".wav")
        chime.exec(["pw-play", "--media-role", "Notification", sound])
    }

    function toggleDoNotDisturb() {
        doNotDisturb = !doNotDisturb
    }

    function hidePreview() {
        if (preview !== null && preview === question)
            return
        previewTimer.stop()
        closeTimer.stop()
        previewPaused = false
        previewClosing = false
        preview = null
        if (question !== null && !held)
            present(question, true)
    }

    function dismissPreview(closedBySender = false) {
        if (!previewVisible || previewClosing || (!closedBySender && preview === question))
            return
        previewTimer.stop()
        previewClosing = true
        closeTimer.restart()
    }

    function pausePreview(paused) {
        if (paused === previewPaused || previewClosing || previewDuration === 0)
            return
        previewPaused = paused
        if (paused) {
            previewTimer.remaining = Math.max(0, previewTimer.remaining - (Date.now() - previewTimer.startedAt))
            previewTimer.stop()
        } else {
            previewTimer.resume()
        }
    }

    function statusOf(notification) {
        if (notification.urgency === NotificationUrgency.Critical)
            return "error"
        return notification.desktopEntry === "screen-capture" ? "success" : "info"
    }

    function imageSource(notification) {
        const image = notification?.image ?? ""
        const iconProviderPath = image.startsWith("image://icon/") ? image.slice("image://icon/".length) : ""
        if (!iconProviderPath.startsWith("/"))
            return image
        return "file://" + iconProviderPath.split("/").map(encodeURIComponent).join("/")
    }

    function samePreview(a, b) {
        return a !== null && b !== null && a.appName === b.appName && a.summary === b.summary && a.body === b.body
    }

    function dismissAll() {
        const snapshotBeforeDismissMutatesModel = notifications.filter(notification => !awaitsAnswer(notification))
        snapshotBeforeDismissMutatesModel.forEach(notification => notification.dismiss())
    }

    function invokeAction(notification, action) {
        const senderReadBeforeInvokeDestroysNotification = [notification?.desktopEntry, notification?.appName].filter(name => name)
        action.invoke()
        pendingSender = senderReadBeforeInvokeDestroysNotification
        actionInvoked()
        if (!focusBlocked)
            Qt.callLater(flushFocus)
    }

    function whenFocusReturns(callback) {
        if (focusBlocked)
            afterFocusReturns = afterFocusReturns.concat([callback])
        else
            callback()
    }

    function flushFocus() {
        const names = pendingSender
        const callbacks = afterFocusReturns
        pendingSender = []
        afterFocusReturns = []
        focusSender(names)
        callbacks.forEach(callback => callback())
    }

    function focusSender(names) {
        if (names.length === 0)
            return
        const wanted = names.map(name => name.toLowerCase())
        const entry = names.map(name => DesktopEntries.heuristicLookup(name)).find(found => found) ?? null
        const matches = toplevel => {
            const appId = (toplevel.appId || "").toLowerCase()
            if (appId.length === 0)
                return false
            if (wanted.includes(appId))
                return true
            const own = DesktopEntries.heuristicLookup(toplevel.appId)
            return entry !== null && own !== null && own.id === entry.id
        }
        const windows = ToplevelManager.toplevels.values.filter(matches)
        if (windows.some(toplevel => toplevel.activated))
            return
        if (windows.length > 0)
            windows[0].activate()
        else if (entry)
            launchOnTheUsersWorkspace(entry)
    }

    function launchOnTheUsersWorkspace(entry) {
        if (entry.runInTerminal || entry.command.length === 0) {
            entry.execute()
            return
        }
        const shellQuote = arg => "'" + arg.replace(/'/g, "'\\''") + "'"
        let command = entry.command.map(shellQuote).join(" ")
        if (entry.workingDirectory)
            command = "cd " + shellQuote(entry.workingDirectory) + " && " + command
        Hyprland.dispatch("hl.dsp.exec_cmd(" + JSON.stringify(command) + ")")
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        actionsSupported: true
        bodyMarkupSupported: false
        imageSupported: true

        onNotification: notification => {
            notification.tracked = true
            if (root.doNotDisturb && notification.urgency !== NotificationUrgency.Critical)
                return
            if (root.listShown)
                return
            if (root.held) {
                root.waiting = notification
                root.waitingSince = Date.now()
                return
            }
            root.present(notification)
        }
    }

    Process { id: chime }

    IpcHandler {
        target: "notifications"
        function doNotDisturb(enabled: bool): void { root.doNotDisturb = enabled }
        function sound(enabled: bool): void { root.soundEnabled = enabled }
        function dismissAll(): void { root.dismissAll() }
        function state(): string {
            return JSON.stringify({ doNotDisturb: root.doNotDisturb, soundEnabled: root.soundEnabled, notifications: root.notifications.map(n => ({
                app: n.appName, summary: n.summary, body: n.body })) })
        }
    }

    FileView {
        path: Quickshell.statePath("notifications.json")
        blockLoading: true
        watchChanges: false
        printErrors: false
        onAdapterUpdated: writeAdapter()
        onLoaded: {
            root.doNotDisturb = savedSettings.doNotDisturb
            root.soundEnabled = savedSettings.soundEnabled
        }

        JsonAdapter {
            id: savedSettings
            property bool doNotDisturb: false
            property bool soundEnabled: true
        }
    }

    Connections {
        target: root.preview
        function onClosed() { root.dismissPreview(true) }
    }

    Timer {
        id: previewTimer
        property real remaining: 0
        property real startedAt: 0
        function resume() {
            startedAt = Date.now()
            interval = Math.max(1, remaining)
            start()
        }
        onTriggered: root.dismissPreview()
    }

    Timer {
        id: closeTimer
        interval: 340
        onTriggered: root.hidePreview()
    }
}
