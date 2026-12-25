pragma Singleton

// The user's card (ProfilePanel.qml): the name shown, the phone number and
// the picture. Only on the phone, in ~/.local/share/nx769j: profile.json
// (readable by the user alone) and avatar.png (512 px, square; shown cut
// round, square in neo). The name is not the system's login.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    readonly property string dir: Quickshell.env("HOME") + "/.local/share/nx769j"
    property string name: ""
    property string phone: ""
    readonly property string shownName: name || Quickshell.env("USER") || ""
    property string photo: "file://" + dir + "/avatar.png"

    function save(n, p) {
        name = n.trim(); phone = p.trim()
        store.setText(JSON.stringify({ name: name, phone: phone }) + "\n")
    }
    FileView {
        id: store
        path: root.dir + "/profile.json"
        printErrors: false
        onSaved: Quickshell.execDetached(["chmod", "600", root.dir + "/profile.json"])     // each save makes a new file
        onLoaded: {
            try { const o = JSON.parse(text()); root.name = o.name || ""; root.phone = o.phone || "" } catch (err) {}
        }
    }

    // A picture of the user's, cut square round what stands out in it. The
    // first one is kept as avatar-original.png.
    property bool busy: false
    property bool failed: false
    function setPhoto(path) {
        if (busy) return
        busy = true; failed = false
        cutter.command = ["sh", "-c", 'cd "$1" && t=.avatar-new.png && vips thumbnail "$2" $t 512 --height 512 --crop attention'
            + ' && { [ -e avatar-original.png ] || [ ! -e avatar.png ] || cp avatar.png avatar-original.png; } && mv $t avatar.png',
            "sh", dir, path]
        cutter.running = true
    }
    Process {
        id: cutter
        onExited: code => {
            root.busy = false
            root.failed = code !== 0
            if (code !== 0) return
            const p = root.photo       // the same path again: read anew (cache: false)
            root.photo = ""
            root.photo = p
        }
    }

    // what other phones read as a contact
    function vcard() {
        const e = s => s.replace(/([\\;,])/g, "\\$1").replace(/\n/g, " ")
        return "BEGIN:VCARD\nVERSION:3.0\nN:" + e(shownName) + "\nFN:" + e(shownName)
             + (phone ? "\nTEL;TYPE=CELL:" + phone.replace(/[^\d+]/g, "") : "") + "\nEND:VCARD\n"
    }
}
