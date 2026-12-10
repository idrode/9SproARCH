// BlueZ pairing agent for BtPanel.qml (ported from the laptop's shell).
//
// Quickshell.Bluetooth registers no agent, and without one BlueZ pairs but
// does not keep the bond (Bonded: no). So: a `bluetoothctl` with its stdin
// open, alive only while `active`. It registers its agent (KeyboardDisplay),
// is made the default one, and gets the requests of the panel's pair().
// When it exits BlueZ drops the agent; bonds already made stay.
//
// Its questions (client/agent.c) come without a newline, so the output is
// read raw and searched in a buffer:
//   [agent] Confirm passkey 123456 (yes/no):    -> "confirm"
//   [agent] Accept pairing (yes/no):             -> "authorize"
//   [agent] Authorize service <uuid> (yes/no):   -> accepted
//   [agent] Enter PIN code:                      -> "pin"
//   [agent] Enter passkey (number in 0-999999):  -> "passkey"
//   [agent] Passkey: 123456 / PIN code: 1234     -> "display"
//   [agent] Request canceled                     -> cleared
import Quickshell
import Quickshell.Io
import QtQuick

Item {
    id: agent
    visible: false

    property bool active: false

    // the panel is pairing: "Accept pairing" needs no question then
    property bool pairingInProgress: false

    // registered as the default agent: pair() may be called
    property bool ready: false

    // pending request: "", "confirm", "authorize", "pin", "passkey", "display"
    property string kind: ""
    property string code: ""

    property int requestTimeoutMs: 30000

    signal canceled()

    function accept() {
        if (kind === "confirm" || kind === "authorize") send("yes")
        clear()
    }
    function reject() {
        if (kind === "confirm" || kind === "authorize") send("no")
        // pin/passkey/display: the panel cancels the pair(), and BlueZ
        // cancels the question ("Request canceled")
        clear()
    }
    function sendCode(text) {
        if (kind !== "pin" && kind !== "passkey") return
        send(text)
        clear()
    }

    function send(line) {
        if (proc.running) proc.write(line + "\n")
    }
    function clear() {
        kind = ""
        code = ""
        requestTimeout.stop()
    }
    function ask(k, c) {
        kind = k
        code = c || ""
        requestTimeout.restart()
    }

    // ── reading its output ──────────────────────────────────────────────
    property string buf: ""

    function feed(data) {
        buf += data.replace(/\x1b\[[0-9;?]*[A-Za-z]/g, "")
                   .replace(/[\x01\x02]/g, "")
                   .replace(/\r/g, "\n")

        const rules = [
            { re: /Default agent request successful/,           fn: m => { agent.ready = true } },
            { re: /Request canceled/,                            fn: m => { agent.clear(); agent.canceled() } },
            { re: /Confirm passkey (\d+) \(yes\/no\):/,          fn: m => agent.ask("confirm", m[1]) },
            { re: /Accept pairing \(yes\/no\):/,                 fn: m => {
                  if (agent.pairingInProgress) agent.send("yes")
                  else agent.ask("authorize") } },
            { re: /Authorize service (\S+) \(yes\/no\):/,        fn: m => agent.send("yes") },
            { re: /Enter PIN code:/,                             fn: m => agent.ask("pin") },
            { re: /Enter passkey \(number in 0-999999\):/,       fn: m => agent.ask("passkey") },
            { re: /\[agent\] (?:Passkey|PIN code): (\d+)/,       fn: m => agent.ask("display", m[1]) },
        ]

        // in order of appearance, dropping what was read: no question twice
        for (;;) {
            let best = null, bestRule = null
            for (const r of rules) {
                const m = r.re.exec(buf)
                if (m && (best === null || m.index < best.index)) { best = m; bestRule = r }
            }
            if (!best) break
            buf = buf.slice(best.index + best[0].length)
            bestRule.fn(best)
        }
        if (buf.length > 512) buf = buf.slice(-256)
    }

    Process {
        id: proc
        command: ["bluetoothctl"]
        running: agent.active
        stdinEnabled: true
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => agent.feed(data)
        }
        onRunningChanged: {
            if (running) {
                agent.buf = ""
                // the default one also gets the pair() of other clients
                proc.write("default-agent\n")
            } else {
                agent.ready = false
                agent.clear()
            }
        }
    }

    // no answer: refused
    Timer {
        id: requestTimeout
        interval: agent.requestTimeoutMs
        onTriggered: { agent.reject(); agent.canceled() }
    }
}
