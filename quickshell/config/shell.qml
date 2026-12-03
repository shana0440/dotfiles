import QtQuick
import Quickshell
import Quickshell.Hyprland
import "Capture"
import "Dock"
import "Lock"
import "MissionControl"
import "Pet"
import "Phone"
import "Sidebar"
import "Wallpaper"
import "WindowSwitcher"
import "Services" as Services

ShellRoot {
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const workspaceChanged = event.name === "workspacev2" || event.name === "activespecialv2"
            const launcherOpened = event.name === "openlayer" && event.data === "vicinae"
            if (!workspaceChanged && !launcherOpened) return
            bar.closeMenus()
            phone.close()
            sidebar.close()
            wallpaperPicker.close()
            screenCapture.dismiss()
            missionControl.close()
            windowSwitcher.close()
        }
    }

    Services.SavedTheme {}
    Bar {
        id: bar
        onMissionControlRequested: missionControl.show()
    }
    Dock { id: dock }
    WallpaperTransition {}
    WallpaperShuffle { id: wallpaperShuffle; locked: lock.locked }
    WallpaperPicker { id: wallpaperPicker; shuffle: wallpaperShuffle }
    ScreenCapture { id: screenCapture }
    MissionControl { id: missionControl }
    WindowSwitcher { id: windowSwitcher }
    Phone { id: phone }
    Sidebar { id: sidebar }
    Pet {
        phone: phone
        walls: dock.visible ? [{ left: dock.wallLeft, right: dock.wallRight }] : []
        onPoked: phone.toggle()
    }
    Lock { id: lock }
}
