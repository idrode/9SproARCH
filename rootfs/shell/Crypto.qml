pragma Singleton
// Live prices for the home screen's widgets (CryptoWidget.qml), from the
// native hyperV app without its window: `hyperv-nativa --feed SYMBOL...`
// prints a line of JSON at each change. It runs only while the home screen
// is seen (20 s more, for a quick look at an app) or the widget sheet is
// open; with the screen off it closes its connections by itself.
// Also the pair shown in the closed island (`pinned`, chosen in the app) and
// the price alerts: `--alerts` runs while one is waiting.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property string app: Quickshell.env("HOME") + "/.local/bin/hyperv-nativa"
    property var wanted: []              // symbols of the widgets (Home.qml)
    property var preview: []             // and of the one being made (WidgetSheet.qml)
    property bool seen: false            // is the home screen in sight?
    property var data: ({})              // symbol -> {base, quote, kind, last, pct, up, vol, spark}
    property real at: 0                  // when the last line came
    property bool stale: false           // over a minute without news: shown dim

    readonly property string pinned: { try { return JSON.parse(settings.text()).settings.island || "" } catch (e) { return "" } }
    readonly property string inIsland: Status.barHidden ? "" : pinned
    readonly property bool near: seen || rest.running
    readonly property string key: Array.from(new Set((near ? wanted : []).concat(preview, inIsland ? [inIsland] : []))).sort().join(" ")
    readonly property bool want: key !== ""
    onSeenChanged: if (seen) rest.stop(); else rest.restart()
    onKeyChanged: again.restart()

    Timer { id: rest; interval: 20000 }
    // stop, and start again with the symbols of now
    Timer {
        id: again
        interval: 250
        onTriggered: {
            if (!root.want) { feed.running = false; return }
            if (feed.running && feed.key === root.key) return
            if (feed.running) { feed.running = false; return }     // onExited starts it
            feed.key = root.key
            feed.command = [root.app, "--feed"].concat(root.key.split(" "))
            feed.began = Date.now()
            feed.running = true
        }
    }
    Timer { id: retry; interval: 15000; onTriggered: again.restart() }
    Process {
        id: feed
        property string key: ""
        property real began: 0
        stdout: SplitParser {
            onRead: line => {
                try { root.data = Object.assign({}, root.data, JSON.parse(line)); root.at = Date.now(); root.stale = false }
                catch (e) { console.warn("crypto feed:", e) }
            }
        }
        // ended by itself at once (not installed?): not in a loop
        onExited: { if (!root.want) return; if (Date.now() - began < 5000 && key === root.key) retry.restart(); else again.restart() }
    }
    Timer {
        interval: 10000; repeat: true
        running: root.want
        onTriggered: root.stale = root.at > 0 && Date.now() - root.at > 60000
    }

    readonly property string files: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/hyperv-nativa/"
    FileView { id: settings; path: root.files + "state.json"; watchChanges: true; printErrors: false; onFileChanged: reload() }
    FileView { id: alerts; path: root.files + "alerts.json"; watchChanges: true; printErrors: false; onFileChanged: reload() }
    readonly property int waiting: { try { return JSON.parse(alerts.text()).filter(a => a.hit === null).length } catch (e) { return 0 } }
    onWaitingChanged: watcher.running = waiting > 0
    Process {
        id: watcher
        command: [root.app, "--alerts"]
        onExited: { alerts.reload(); watchAgain.restart() }
    }
    Timer { id: watchAgain; interval: 15000; onTriggered: if (root.waiting > 0) watcher.running = true }

    // opens the app on a coin (or brings it to the front)
    function open(symbol) { Status.joinWindows(); Quickshell.execDetached([app].concat(symbol ? ["--symbol=" + symbol] : [])) }

    // The coins' icons (CoinBadge.qml), from hyperV's own cache; those not
    // there yet are fetched by scripts/coin-icons.sh.
    readonly property string iconDir: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/hyperv-nativa/icons/"
    property var icons: ({})             // base -> true: its file is there
    property var iconAsked: ({})
    property var iconQueue: []
    function needIcon(b) {
        if (!b || iconAsked[b]) return
        iconAsked[b] = true
        iconQueue.push(b)
        if (!iconGet.running) iconSoon.restart()
    }
    Timer {
        id: iconSoon
        interval: 60
        onTriggered: {
            if (iconGet.running || !root.iconQueue.length) return
            iconGet.command = [Quickshell.shellPath("scripts/coin-icons.sh"), root.iconDir].concat(root.iconQueue)
            root.iconQueue = []
            iconGet.running = true
        }
    }
    Timer { id: iconLater; interval: 60000; onTriggered: { root.iconQueue = root.iconQueue.concat(late); late = []; iconSoon.restart() } property var late: [] }
    Process {
        id: iconGet
        stdout: SplitParser {
            onRead: line => {
                const [how, b] = line.split(" ")
                if (how === "ok") root.icons = Object.assign({}, root.icons, { [b]: true })
                else if (how === "later") { iconLater.late.push(b); iconLater.start() }
            }
        }
        onExited: if (root.iconQueue.length) iconSoon.restart()
    }

    readonly property var coins: ({ BTC: "#f7931a", ETH: "#627eea", SOL: "#9945ff", BNB: "#c99400", XRP: "#4b5a66", DOGE: "#a68b22", HYPE: "#259c8d", ADA: "#0033ad", AVAX: "#e84142", LINK: "#2a5ada", SUI: "#3b86cf", TRX: "#d8060a" })
    function coinColor(b) {              // as in the app (Theme.qml there)
        if (coins[b]) return coins[b]
        let h = 0
        for (let i = 0; i < b.length; i++) h += b.charCodeAt(i)
        return Qt.hsla((h * 47 % 360) / 360, 0.5, 0.42, 1)
    }
    // before the first price: what the symbol itself says
    function about(symbol) {
        const d = data[symbol]
        if (d) return d
        const t = symbol.slice(symbol.indexOf(":") + 1).replace(/\.P$/, "")
        return { base: t.replace(/(?!^)(USDT|USDC|FDUSD)$/, ""), quote: "", kind: "", last: "—", pct: "", up: true, spark: null }
    }
    function upColor(up) { return Theme.side ? (up ? Theme.sAccent : Theme.sError) : Theme.neo ? (up ? "#007a55" : Theme.neoOrangeText) : (up ? "#00ffb7" : "#ff6b6b") }
}
