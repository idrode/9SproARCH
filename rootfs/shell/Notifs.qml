pragma Singleton
// Notifications: the shell is the session's freedesktop notification
// server (org.freedesktop.Notifications). Linux apps post here directly;
// the Android apps (Droidloom) through nx769j-notif-bridge, which also
// carries their actions back to Android.
// - Any notification: NotifBanner.qml shows it under the island for a
//   few seconds (latest / bannerSerial).
// - An incoming call (hint category = "call.incoming"): CallRinger.qml
//   full screen, the ringtone in a loop, screen on, no sleep; the lock
//   screen reads $XDG_RUNTIME_DIR/nx769j-call-ringing ("app<TAB>who", and
//   "<TAB>reject" if it can be rejected: apps/telefono) and answers through
//   nx769j-call-cmd (answer | silence | reject).
// Test: qs ipc call notifs test "Título" "Texto" | testCall "Quién"
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick

Singleton {
    id: root

    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR")
    readonly property string ringtone: "/usr/share/sounds/freedesktop/stereo/phone-incoming-call.oga"
    readonly property var list: server.trackedNotifications

    property var latest: null       // the one the banner shows
    property int bannerSerial: 0    // bumps on each new one (re-shows the banner)
    property var call: null         // the incoming call ringing, or null
    property bool silenced: false   // ringing muted by the user (card stays)

    function isCall(n) {
        return n && n.hints && n.hints["category"] === "call.incoming"
    }
    // a notification's icon: an image, a file, or a theme icon name
    function iconOf(n) {
        if (!n) return ""
        if (n.image) return n.image
        const i = n.appIcon || n.desktopEntry || ""
        if (i === "") return ""
        if (i.startsWith("/")) return "file://" + i
        if (i.includes("://")) return i
        return Quickshell.iconPath(i, true)
    }
    function action(n, id) {
        if (!n || !n.actions) return null
        for (let i = 0; i < n.actions.length; i++)
            if (n.actions[i].identifier === id) return n.actions[i]
        return null
    }
    // tap: the default action if any (Android: opens the app)
    function open(n) {
        if (n && n.hints && n.hints["x-nx769j-updates"]) { n.dismiss(); Updates.asked(); return }
        // a price alert of hyperV: the app on that coin
        if (n && n.hints && n.hints["x-nx769j-hyperv"]) { const s = n.hints["x-nx769j-hyperv"]; n.dismiss(); Crypto.open(s); return }
        const a = action(n, "default")
        if (a) a.invoke()
    }

    // when each one came (the server keeps no time): id -> ms
    property var times: ({})
    function agoOf(ms, now) {
        const m = Math.floor((now.getTime() - ms) / 60000)
        return m < 1 ? "ahora" : m < 60 ? "hace " + m + " min"
             : m < 1440 ? "hace " + Math.floor(m / 60) + " h" : "hace " + Math.floor(m / 1440) + " d"
    }
    function ago(n) { return n && times[n.id] ? agoOf(times[n.id], Status.now) : "" }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        actionsSupported: true
        imageSupported: true
        extraHints: ["category", "x-nx769j-android", "x-nx769j-updates", "x-nx769j-hyperv"]
        onNotification: n => {
            n.tracked = true
            root.times[n.id] = Date.now()
            n.closed.connect(() => {
                if (root.call === n) root.endCall()
                if (root.latest === n) root.latest = null
            })
            if (root.isCall(n)) root.ring(n)
            else {
                root.latest = n
                root.bannerSerial++
            }
        }
    }

    function ring(n) {
        call = n
        silenced = false
        callFile.setText((n.appName || "") + "\t" + (n.summary || "") + (action(n, "reject") ? "\treject" : "") + "\n")
        Quickshell.execDetached(["nx769j-screen", "on"])
        autoEnd.restart()
    }
    function endCall() {
        call = null
        silenced = false
        callFile.setText("\n")
        autoEnd.stop()
    }
    function answer() {
        if (!call) return
        const n = call
        const a = action(n, "answer") || action(n, "default")
        endCall()
        if (a) a.invoke()
    }
    function reject() {
        if (!call) return
        const a = action(call, "reject")
        endCall()
        if (a) a.invoke()
    }
    function silence() {
        if (!call) return
        silenced = true
        callFile.setText("\n")
    }
    // the card disappears by itself if nobody ends it (2 min)
    Timer { id: autoEnd; interval: 120000; onTriggered: root.endCall() }

    FileView { id: callFile; path: root.runDir + "/nx769j-call-ringing" }
    FileView {      // the lock screen's buttons
        id: cmdFile
        path: root.runDir + "/nx769j-call-cmd"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const c = text().trim()
            if (c === "") return
            if (c.startsWith("answer")) root.answer()
            else if (c.startsWith("silence")) root.silence()
            else if (c.startsWith("reject")) root.reject()
            setText("\n")
        }
    }

    Process {      // the ringtone, over and over
        running: root.call !== null && !root.silenced && !Silence.on    // side switch: the card shows, no sound
        command: ["sh", "-c", "trap 'kill $p 2>/dev/null; exit' TERM INT; " +
                  "while :; do pw-play '" + root.ringtone + "' & p=$!; wait $p; sleep 0.2; done"]
    }
    Process {      // no sleep while a call rings
        running: root.call !== null
        command: ["systemd-inhibit", "--what=sleep:idle", "--who=Llamada",
                  "--why=Llamada entrante", "--mode=block", "sleep", "infinity"]
    }

    // qs ipc call notifs test "Título" "Texto" | testCall "Quién" | answer | silence
    IpcHandler {
        target: "notifs"
        function test(title: string, body: string) {
            Quickshell.execDetached(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                "--object-path", "/org/freedesktop/Notifications", "--method", "org.freedesktop.Notifications.Notify",
                "Prueba", "0", "dialog-information", title, body, "[]", "{}", "int32 -1"])
        }
        function testCall(who: string) {
            Quickshell.execDetached(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                "--object-path", "/org/freedesktop/Notifications", "--method", "org.freedesktop.Notifications.Notify",
                "Prueba", "0", "call-start", who, "Llamada entrante", "['default', 'Abrir', 'answer', 'Contestar']",
                "{'category': <'call.incoming'>, 'urgency': <byte 2>}", "int32 -1"])
        }
        function answer() { root.answer() }
        function silence() { root.silence() }
        function end() { if (root.call) root.call.dismiss() }
        function count(): int { return root.list.values.length }
    }

    Component.onCompleted: {
        callFile.setText("\n")
        cmdFile.setText("\n")
    }
}
