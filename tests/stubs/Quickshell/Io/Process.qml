import QtQuick
import "../../Canned.js" as Canned
// Test stand-in for Quickshell.Io.Process: "runs" the command by finishing after 5 ms.
//   curl              asks Canned.js for the url (the last argument) and prints body + "\n" + status
//   mpv               prints nothing and exits 0 (a url containing "/fail/" makes it exit 2)
//   download script   [sh -c S sh UA name url site dir sub]  prints dir[/sub]/name
//   cache script      [sh -c S sh UA name url site]      prints /cache/name
// A url containing "/fail/" makes the scripts exit 1 with no output, like curl being refused.
QtObject {
    id: p
    property var command: []
    property bool running: false
    property var stdout: null
    signal exited(int exitCode, int exitStatus)
    property Timer fake: Timer {
        interval: 5
        running: p.running
        onTriggered: {
            p.running = false
            Canned.note(p.command)
            let text = "", code = 0
            if (p.command[0] === "curl") {
                const r = Canned.respond(p.command[p.command.length - 1])
                text = r.body + "\n" + r.status
            } else if (p.command[0] === "mpv") {
                code = String(p.command[p.command.length - 1]).indexOf("/fail/") >= 0 ? 2 : 0
            } else {
                const failing = String(p.command[6]).indexOf("/fail/") >= 0
                const isDownload = p.command.length === 10
                const sub = isDownload && p.command[9] !== "" ? "/" + p.command[9] : ""
                text = failing ? "" : (isDownload ? p.command[8] + sub + "/" + p.command[5] : "/cache/" + p.command[5]) + "\n"
                code = failing ? 1 : 0
            }
            if (p.stdout) {
                p.stdout.text = text
                p.stdout.streamFinished()
            }
            p.exited(code, 0)
        }
    }
}
