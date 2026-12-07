// System state for the island's htop-like view (SysHtopView.qml), from the
// laptop's SysInfo.qml: CPU and memory history, per-core use, memory and
// swap, load, tasks, uptime and the processes using most CPU.
// Polls only while `active` (the island open): every second for the graphs
// (so they fill up fast), every 2 s for the processes (top). The history is
// kept between openings.
import Quickshell
import Quickshell.Io
import QtQuick

Item {
    id: root
    visible: false

    property bool active: false

    property var cpuHistory: []
    property var ramHistory: []
    property int historySize: 30

    property real cpuPercent: 0
    property real ramPercent: 0
    property int  ramUsedMB:  0
    property int  totalRamMB: 0
    property int  swapUsedMB:  0
    property int  swapTotalMB: 0

    property var    coreUsage:    []    // % per core, cpu0..cpuN
    property string loadAvg:      ""
    property int    tasksTotal:   0
    property int    tasksRunning: 0
    property string uptimeText:   ""
    property var    topProcs:     []    // [{pid, user, cpu, mem, name}], %CPU desc.

    property var _lastStat: []          // [{busy, total}]: total, then each core

    // ── /proc: CPU (total and per core), memory, swap, load, uptime ─────
    Process {
        id: procStat
        command: ["sh", "-c",
            "grep '^cpu' /proc/stat; echo '#mem';"
            + " awk '/^(MemTotal|MemAvailable|SwapTotal|SwapFree):/{print $2}' /proc/meminfo;"
            + " echo '#load'; cat /proc/loadavg; echo '#up'; cut -d' ' -f1 /proc/uptime"]
        stdout: StdioCollector { onStreamFinished: root.parseStat(text) }
    }
    function parseStat(text) {
        let sec = "cpu"
        const stat = [], mem = []
        for (const raw of text.split("\n")) {
            const line = raw.trim()
            if (line === "") continue
            if (line[0] === "#") { sec = line.slice(1); continue }
            const f = line.split(/\s+/)
            if (sec === "cpu") {
                // user nice system idle iowait irq softirq steal
                const v = f.slice(1, 9).map(x => parseFloat(x) || 0)
                const total = v.reduce((a, b) => a + b, 0)
                stat.push({ busy: total - v[3] - v[4], total: total })
            } else if (sec === "mem") {
                mem.push(parseInt(f[0]) || 0)
            } else if (sec === "load") {
                loadAvg = f.slice(0, 3).join(" ")
                const rt = (f[3] || "").split("/")
                tasksRunning = parseInt(rt[0]) || 0
                tasksTotal   = parseInt(rt[1]) || 0
            } else if (sec === "up") {
                const secs = Math.floor(parseFloat(f[0]) || 0)
                const d = Math.floor(secs / 86400)
                const h = Math.floor(secs % 86400 / 3600)
                const m = Math.floor(secs % 3600 / 60)
                uptimeText = (d > 0 ? d + "d " : "") + String(h).padStart(2, "0") + ":" + String(m).padStart(2, "0")
            }
        }
        const pct = (c, p) => {
            const dt = c.total - p.total
            return dt > 0 ? Math.max(0, Math.min(100, (c.busy - p.busy) / dt * 100)) : 0
        }
        if (_lastStat.length === stat.length && stat.length > 0) {
            cpuPercent = pct(stat[0], _lastStat[0])
            coreUsage = stat.slice(1).map((c, i) => pct(c, _lastStat[i + 1]))
            push("cpu", cpuPercent)
        } else {
            coreUsage = stat.slice(1).map(() => 0)
        }
        _lastStat = stat
        if (mem.length === 4) {     // kB: MemTotal MemAvailable SwapTotal SwapFree
            totalRamMB = Math.round(mem[0] / 1024)
            ramUsedMB  = Math.round((mem[0] - mem[1]) / 1024)
            ramPercent = mem[0] > 0 ? (mem[0] - mem[1]) / mem[0] * 100 : 0
            swapTotalMB = Math.round(mem[2] / 1024)
            swapUsedMB  = Math.round((mem[2] - mem[3]) / 1024)
            push("ram", ramPercent)
        }
    }

    // ── Processes using most CPU (second frame of top: the first is off) ─
    Process {
        id: procTop
        command: ["sh", "-c", "LC_ALL=C top -bn2 -d0.5 -o %CPU -w 512"
            + " | awk '/^ *PID/{f++; next} f==2 && n<8 {print $1, $2, $9, $10, $12; n++}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const procs = []
                for (const raw of text.split("\n")) {
                    const f = raw.trim().split(/\s+/)   // PID USER %CPU %MEM COMMAND
                    const cpu = parseFloat(f[2])
                    if (!isNaN(cpu) && f[4])
                        procs.push({ pid: f[0], user: f[1], cpu: cpu,
                                     mem: parseFloat(f[3]) || 0, name: f.slice(4).join(" ") })
                }
                root.topProcs = procs
            }
        }
    }

    function push(which, v) {
        const a = (which === "cpu" ? cpuHistory : ramHistory).concat([v])
        if (a.length > historySize) a.shift()
        if (which === "cpu") cpuHistory = a
        else ramHistory = a
    }

    function fmtGB(mb) { return (mb / 1024).toFixed(1) + "G" }

    Timer {
        interval: 1000; repeat: true; triggeredOnStart: true
        running: root.active
        onTriggered: procStat.running = true
    }
    Timer {
        interval: 2000; repeat: true; triggeredOnStart: true
        running: root.active
        onTriggered: procTop.running = true
    }
}
