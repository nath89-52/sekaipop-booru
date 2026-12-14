import QtQuick
import QtMultimedia

// The inline video preview of the viewer (Popup.qml loads this file only when asked, so that a
// missing Qt Multimedia only costs the preview, never the whole popup). A local file, in a loop,
// without sound (no audio output is created at all). A click pauses or resumes.
Item {
    id: pane

    property url source: ""
    readonly property MediaPlayer mediaPlayer: player
    signal failed(string why)

    function toggle() {
        if (player.playbackState === MediaPlayer.PlayingState)
            player.pause()
        else
            player.play()
    }

    // The player is started once the media is loaded (play() right at the source change is too
    // early: the player does not have the new source yet).
    property bool started: false
    onSourceChanged: pane.started = false

    MediaPlayer {
        id: player
        source: pane.source
        videoOutput: out
        loops: MediaPlayer.Infinite
        onErrorOccurred: (error, errorString) => pane.failed(errorString)
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia && !pane.started) {
                pane.started = true
                player.play()
            }
        }
    }

    VideoOutput {
        id: out
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectFit
    }

    MouseArea {
        anchors.fill: parent
        onClicked: pane.toggle()
    }
}
