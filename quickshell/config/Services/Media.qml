pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

Singleton {
    id: root

    property var lastSelectedPlayer: null
    readonly property var player: {
        const players = Mpris.players.values
        return players.find(player => player.isPlaying)
            ?? (players.includes(lastSelectedPlayer) ? lastSelectedPlayer : players[0]) ?? null
    }

    function rememberPlayerOutsideSelectionBinding() { lastSelectedPlayer = player }
    onPlayerChanged: Qt.callLater(rememberPlayerOutsideSelectionBinding)
    property bool pipewirePlaying: false
    readonly property bool playing: pipewirePlaying
    readonly property string title: player?.trackTitle || (playing ? "Audio playing" : "No media")
    readonly property string artist: player?.trackArtist || player?.identity || (playing ? "System audio" : "Nothing is playing")

    Process {
        id: playbackMonitor
        command: ["pipewire-playback-monitor"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                root.pipewirePlaying = JSON.parse(data).playing === true
            }
        }
        onRunningChanged: {
            if (!running) {
                root.pipewirePlaying = false
                playbackMonitorRetry.restart()
            }
        }
    }

    IpcHandler {
        target: "media"
        function next(): void { if (root.player?.canGoNext) root.player.next() }
        function previous(): void { if (root.player?.canGoPrevious) root.player.previous() }
        function playPause(): void { if (root.player?.canTogglePlaying) root.player.togglePlaying() }
        function stop(): void { if (root.player?.canControl) root.player.stop() }
        function state(): string {
            return JSON.stringify({
                player: root.player?.identity ?? null,
                title: root.title,
                artist: root.artist,
                playing: root.player?.isPlaying ?? false
            })
        }
    }

    Timer {
        id: playbackMonitorRetry
        interval: 2000
        onTriggered: playbackMonitor.running = true
    }
}
