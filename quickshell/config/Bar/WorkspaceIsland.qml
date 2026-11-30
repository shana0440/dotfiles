import QtQuick
import Quickshell.Hyprland
import "../Components" as Components

Components.Surface {
    id: root

    required property var monitor
    readonly property var scratchpad: Hyprland.workspaces.values.find(ws => ws.name === "special:magic") ?? null
    readonly property bool scratchpadOpen: monitor?.lastIpcObject?.specialWorkspace?.name === "special:magic"

    signal missionControlRequested()

    width: workspaceRow.width + 6
    radius: height / 2

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activespecialv2")
                Hyprland.refreshMonitors()
        }
    }

    Row {
        id: workspaceRow
        anchors.centerIn: parent

        Components.IconButton {
            width: 32
            height: 24
            radius: height / 2
            icon: "nixos"
            iconSize: 16
            tooltip: "Mission Control"
            onClicked: root.missionControlRequested()
        }

        Repeater {
            model: 10

            WorkspaceButton {
                required property int index
                workspaceId: index + 1
            }
        }

        Components.IconButton {
            visible: root.scratchpadOpen || (root.scratchpad?.toplevels.values.length ?? 0) > 0
            width: 26
            height: 24
            radius: height / 2
            icon: "scratchpad"
            iconSize: 15
            highlighted: root.scratchpadOpen
            tooltip: (root.scratchpadOpen ? "Hide scratchpad" : "Show scratchpad") + " (Alt+S)"
            onClicked: Hyprland.dispatch('hl.dsp.workspace.toggle_special("magic")')
        }
    }
}
