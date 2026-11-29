import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../Theme" as Theme
import "../Components" as Components
import "../Services" as Services

Components.ExpandableIsland {
    id: root

    property real availableWidth: 0
    property int islandHeight: 32
    property string page: "compact"
    readonly property bool soundOpen: page === "sound"
    readonly property bool pomodoroOpen: page === "pomodoro"
    readonly property bool showingBackground: page === "background"
    readonly property int buttonSize: 28
    readonly property int buttonSpacing: 4
    readonly property int padding: 8
    property int entriesRevision: 0
    readonly property var backgroundApps: SystemTray.items.values.filter(item => item.id !== "Fcitx")
    readonly property bool menuOpen: trayMenu.visible

    function openMenu(item) {
        trayMenu.open(item)
    }

    function backgroundIcon(item) {
        const themed = item.icon.match(/^image:\/\/icon\/([^?]+)$/)?.[1]
        if (!themed || Quickshell.iconPath(themed, true))
            return item.icon
        root.entriesRevision
        return Quickshell.iconPath(DesktopEntries.heuristicLookup(item.id)?.icon || "application-x-executable", true)
    }

    function openPomodoro() {
        if (Services.Pomodoro.hasSession)
            page = "pomodoro"
    }

    function openBackground() {
        if (backgroundApps.length > 0)
            page = "background"
    }

    function close() {
        page = "compact"
    }

    function pressBackgroundApp(item, mouseButton) {
        if (mouseButton === Qt.RightButton || (mouseButton === Qt.LeftButton && item.onlyMenu)) {
            if (item.hasMenu)
                root.openMenu(item)
        } else if (mouseButton === Qt.MiddleButton) {
            item.secondaryActivate()
        } else {
            item.activate()
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom" && event.data === "pointerPressed" && root.showingBackground
                    && !islandHover.hovered && !trayMenu.hovered)
                root.close()
        }
    }

    Connections {
        target: Services.Pomodoro
        function onHasSessionChanged() {
            if (root.pomodoroOpen && !Services.Pomodoro.hasSession)
                root.close()
        }
    }

    HoverHandler { id: islandHover }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { root.entriesRevision++ }
    }

    alignment: Qt.AlignRight
    restingHeight: islandHeight
    expanded: soundOpen || pomodoroOpen
    satellitesMerged: expanded || showingBackground
    targetRadius: expanded ? 16 : islandHeight / 2
    activeView: soundOpen ? soundView : pomodoroOpen ? pomodoroControls
        : showingBackground ? backgroundView : compactView

    views: [
        Item {
            id: compactView
            width: statusButtons.implicitWidth + 2 * root.padding
            height: root.islandHeight

            Row {
                id: statusButtons
                anchors.centerIn: parent
                spacing: root.buttonSpacing

                Components.IconButton {
                    width: root.buttonSize
                    height: root.islandHeight - 8
                    radius: 4
                    iconSize: 18
                    enabled: Services.Sound.audio !== null
                    icon: Services.Sound.muted || Services.Sound.volume === 0 ? "speakerMuted"
                        : Services.Sound.volume < 0.34 ? "speakerLow"
                        : Services.Sound.volume < 0.67 ? "speakerMedium" : "speaker"
                    tooltip: Services.Sound.muted ? "Muted" : "Volume " + Math.round(Services.Sound.volume * 100) + "%"
                    onClicked: root.page = "sound"

                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => Services.Sound.setVolume(Services.Sound.sink,
                            Services.Sound.volume + (event.angleDelta.y || event.angleDelta.x) / 120 * 0.05)
                    }
                }
                Components.IconButton {
                    visible: root.backgroundApps.length > 0
                    width: root.buttonSize
                    height: root.islandHeight - 8
                    radius: 4
                    iconSize: 18
                    icon: "backgroundApps"
                    tooltip: "Background apps"
                    onClicked: root.openBackground()
                }
            }
        },
        Item {
            id: backgroundView
            readonly property real chromeWidth: 2 * root.padding + root.buttonSpacing + root.buttonSize
            readonly property real stripWidth: Math.max(0, Math.min(backgroundStrip.contentWidth,
                root.availableWidth - chromeWidth))
            width: chromeWidth + stripWidth
            height: root.islandHeight

            AppStrip {
                id: backgroundStrip
                x: root.padding
                y: 4
                width: backgroundView.stripWidth
                height: parent.height - 8
                step: root.buttonSize + root.buttonSpacing

                Repeater {
                    model: root.backgroundApps

                    AppButton {
                        required property SystemTrayItem modelData

                        label: modelData.tooltipTitle || modelData.title || modelData.id
                        iconSource: root.backgroundIcon(modelData)
                        badged: modelData.status === Status.NeedsAttention
                        dimmed: modelData.status === Status.Passive
                        onPressed: mouseButton => root.pressBackgroundApp(modelData, mouseButton)
                    }
                }
            }

            Components.IconButton {
                anchors.right: parent.right
                anchors.rightMargin: root.padding
                anchors.verticalCenter: parent.verticalCenter
                width: root.buttonSize
                height: root.islandHeight - 8
                radius: 4
                iconSize: 18
                icon: "backgroundApps"
                selected: true
                tooltip: "Hide background apps"
                onClicked: root.close()
            }
        },
        SoundView {
            id: soundView
            active: root.soundOpen
        },
        PomodoroControls {
            id: pomodoroControls
            onCloseRequested: root.close()
        }
    ]

    onBackgroundAppsChanged: if (showingBackground && backgroundApps.length === 0) close()
    onShowingBackgroundChanged: if (!showingBackground) trayMenu.close()

    TrayMenu {
        id: trayMenu
        island: root
    }

    IpcHandler {
        target: "status"
        function showBackground(): void { root.openBackground() }
        function hideBackground(): void { if (root.showingBackground) root.close() }
        function toggleBackground(): void { root.showingBackground ? root.close() : root.openBackground() }
        function activate(id: string): bool {
            const item = root.backgroundApps.find(item => item.id === id)
            item?.activate()
            return item !== undefined
        }
        function openMenu(id: string): bool {
            const item = root.backgroundApps.find(item => item.id === id)
            if (!item?.hasMenu)
                return false
            root.openBackground()
            root.openMenu(item)
            return true
        }
        function closeMenu(): void { trayMenu.close() }
        function showSound(): void { root.page = "sound" }
        function hideSound(): void { if (root.soundOpen) root.close() }
        function showPomodoro(): void { root.openPomodoro() }
        function hidePomodoro(): void { if (root.pomodoroOpen) root.close() }
        function state(): string {
            return JSON.stringify({
                sound: root.soundOpen,
                pomodoro: root.pomodoroOpen,
                background: {
                    shown: root.showingBackground,
                    menu: trayMenu.visible ? trayMenu.trayItem?.id ?? null : null,
                    apps: root.backgroundApps.map(item => ({
                        id: item.id, title: item.tooltipTitle || item.title,
                        status: ["passive", "active", "needsAttention"][item.status] ?? "active",
                        hasMenu: item.hasMenu
                    }))
                }
            })
        }
    }
}
