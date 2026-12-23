pragma Singleton
// A call in progress, from any app (Telegram on Droidloom, later Calls):
// "some app is capturing the microphone" (an uncorked source output other
// than our own mono mic loopback, nx769j_mic.capture). While it lasts:
// - no idle lock / screen off / suspend (systemd-inhibit sleep:idle: the
//   90 s suspend would cut the call);
// - the proximity sensor (iio-sensor-proxy, monitor-sensor) turns the
//   screen and the touchscreen off at the ear (nx769j-screen off) and back
//   on away from it, so the ear cannot press the island.
// Recording a voice note also counts (also held to the ear). The modem's
// calls do not capture anything here (the DSP carries them): their service
// (apps/telefono) says so in $XDG_RUNTIME_DIR/nx769j-call-active.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property bool mic: false        // an app has the mic
    property bool modem: false      // a call of the modem
    property bool forced: false     // tests
    readonly property bool active: mic || modem || forced
    property bool near: false       // something at the proximity sensor
    property bool screenOff: false  // we turned the screen off (and must turn it on)

    function update() {
        const off = active && near
        if (off && !screenOff) {
            screenOff = true
            Quickshell.execDetached(["nx769j-screen", "off"])
        } else if (!off && screenOff) {
            screenOff = false
            Quickshell.execDetached(["nx769j-screen", "on"])
        }
    }
    onActiveChanged: { if (!active) near = false; update() }
    onNearChanged: update()

    // mic users, re-read on every source-output event
    Process {
        running: true
        command: ["pactl", "subscribe"]
        stdout: SplitParser { onRead: l => { if (l.includes("source-output")) recheck.restart() } }
    }
    Timer { id: recheck; interval: 250; onTriggered: probe.running = true }
    Process {
        id: probe
        command: ["pactl", "-f", "json", "list", "source-outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                let on = false
                try {
                    for (const o of JSON.parse(text)) {
                        const name = (o.properties && o.properties["node.name"]) || ""
                        if (!o.corked && name !== "nx769j_mic.capture"
                            && name !== "nx769j_record") on = true      // the screen recorder (Recorder.qml)
                    }
                } catch (e) {}
                root.mic = on
            }
        }
    }

    FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/nx769j-call-active"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.modem = text().trim() !== ""
        onLoadFailed: root.modem = false
    }

    Process {      // the proximity sensor, only during a call
        running: root.active
        command: ["monitor-sensor", "--proximity"]
        stdout: SplitParser {
            onRead: l => {
                // "=== Has proximity sensor (near: 1)" / "Proximity value changed: 1"
                const m = l.match(/near: (\d)|value changed: (\d)/)
                if (m) root.near = (m[1] || m[2]) === "1"
            }
        }
        onRunningChanged: if (!running) root.near = false
    }
    Process {      // no idle lock, screen off or suspend during a call
        running: root.active
        command: ["systemd-inhibit", "--what=sleep:idle", "--who=Llamada",
                  "--why=Llamada en curso", "--mode=block", "sleep", "infinity"]
    }

    // qs ipc call incall state | near | far   (tests)
    IpcHandler {
        target: "incall"
        function state(): string { return "active " + root.active + " near " + root.near + " screenOff " + root.screenOff }
        function near() { root.near = true }
        function far() { root.near = false }
        function test(on: bool) { root.forced = on }
    }

    Component.onCompleted: probe.running = true
}
