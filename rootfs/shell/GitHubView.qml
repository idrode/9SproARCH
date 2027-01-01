// The island's GitHub page (GitHub.qml asks): the user, the year's
// contributions, the repositories, the open work and the notices; a tap on a
// repository shows its commits, Actions, pull requests and issues. What is
// not here opens in the browser, or in the terminal with gh (nx769j-gh).
import Quickshell.Widgets
import QtQuick

Item {
    id: page
    property real viewWidth: 500
    property real maxHeight: 560
    property bool active: false             // on screen: ask
    signal leave()                          // something was opened: close the island

    property int tab: 0
    readonly property bool scrolls: flick.interactive
    readonly property var r: GitHub.repo
    readonly property int work: GitHub.prs.length + GitHub.reviews.length + GitHub.issues.length
    function go(url) { GitHub.browse(url); page.leave() }
    // the rows come in one by one (Rise.qml) as the page shows or changes, not
    // when GitHub answers again with the same: `fresh` for a while after a touch
    signal entering()
    property bool fresh: false
    function freshen(ms) { fresh = true; staleTimer.interval = ms; staleTimer.restart() }
    Timer { id: staleTimer; onTriggered: page.fresh = false }
    function arrive() { freshen(GitHub.user ? 500 : 6000); entering(); GitHub.load(false) }
    function goTab(i) { if (i === tab) return; freshen(400); tab = i }
    function openRepo(r) { freshen(6000); GitHub.openRepo(r) }
    onActiveChanged: if (active) arrive()
    Component.onCompleted: if (active) arrive()
    onTabChanged: flick.contentY = 0
    onRChanged: flick.contentY = 0

    width: viewWidth
    implicitHeight: flick.y + flick.height

    // ── Who, or which repository ────────────────────────────────────────
    Item {
        id: head
        width: parent.width; height: 56
        property real k: 1
        Rise { id: headRise; item: head }
        Connections { target: page; function onEntering() { headRise.restart() } }
        Round { id: backKey; visible: !!page.r; anchors.verticalCenter: parent.verticalCenter; icon: "arrow_back"; onTapped: { page.freshen(400); GitHub.closeRepo() } }
        ClippingRectangle {
            id: face
            visible: !page.r
            width: 54; height: 54; radius: Theme.r(54 * (0.5 - 0.16 * Math.min(1, head.k))); scale: 0.4 + 0.6 * head.k
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.qsRow
            Image { anchors.fill: parent; source: GitHub.user ? GitHub.user.avatarUrl : ""; asynchronous: true; sourceSize: Qt.size(108, 108) }
        }
        Column {
            anchors { left: face.right; leftMargin: 12; right: keys.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 1
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font { pixelSize: Theme.hue(20, 22); weight: Theme.hue(Font.Normal, Font.Medium); letterSpacing: Theme.thin ? 1 : 0 }
                    text: page.r ? page.r.name : GitHub.user ? GitHub.user.name : "GitHub" }
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font { pixelSize: 13; weight: Font.Normal } color: Theme.qsMuted
                    text: page.r ? page.r.nameWithOwner.split("/")[0] + (page.r.isPrivate ? "  ·  privado" : "  ·  público")
                        : GitHub.user ? "@" + GitHub.user.login + "  ·  " + GitHub.user.followers + (GitHub.user.followers === 1 ? " seguidor" : " seguidores")
                        : GitHub.busy ? "Conectando…" : "" }
        }
        Row {
            id: keys
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Round { icon: "refresh"; onTapped: GitHub.load(true)
                    RotationAnimation on turn { running: GitHub.busy && page.active; from: 0; to: 360; duration: 900; loops: Animation.Infinite; alwaysRunToEnd: true } }
            Round { visible: !page.r; icon: "terminal"; onTapped: { GitHub.terminal(); page.leave() } }
            Round { icon: "open_in_new"; enabled: !!(page.r || GitHub.user); onTapped: page.go(page.r ? page.r.url : GitHub.user.url) }
        }
    }

    // ── Tabs ────────────────────────────────────────────────────────────
    Row {
        id: tabs
        visible: !page.r
        y: head.height + 12
        spacing: 6
        readonly property real room: page.width - 3 * spacing
        Repeater {
            model: [{ t: "Inicio", i: "home", n: 0 }, { t: "Repos", i: "book_2", n: GitHub.user ? GitHub.user.repos : 0 },
                    { t: "Pendiente", i: "task_alt", n: page.work }, { t: "Avisos", i: "notifications", n: GitHub.notices.length }]
            Rectangle {         // the chosen one is wider and says its name
                id: tabKey
                required property var modelData
                required property int index
                readonly property bool on: page.tab === index
                readonly property color ink: on ? Theme.qsMintInk : Theme.qsRowInk
                width: tabs.room * (on ? 0.4 : 0.2); height: 50
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                radius: Theme.r(on !== Theme.mango || tabTap.pressed ? 25 : 16)
                Behavior on radius { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                color: on ? Theme.qsMint : tabTap.pressed ? Theme.qsRowPress : Theme.qsTile
                Behavior on color { ColorAnimation { duration: 160 } }
                border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                clip: true
                Row {
                    anchors.centerIn: parent
                    spacing: 7
                    Thick { anchors.verticalCenter: parent.verticalCenter; text: tabKey.modelData.i; font.pixelSize: 25; color: tabKey.ink }
                    Label { visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; font { pixelSize: 14; weight: Theme.hue(Font.Normal, Font.Medium) } color: tabKey.ink
                            text: (tabKey.on ? tabKey.modelData.t : "") + (tabKey.modelData.n > 0 ? (tabKey.on ? "  " : "") + tabKey.modelData.n : "") }
                }
                MouseArea { id: tabTap; anchors.fill: parent; onClicked: page.goTab(tabKey.index) }
            }
        }
    }

    Flickable {
        id: flick
        y: head.height + (page.r ? 12 : 76)
        width: parent.width
        height: Math.min(col.implicitHeight, page.maxHeight - y)
        contentHeight: col.implicitHeight
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: col
            width: flick.width
            spacing: 8

            Label { visible: GitHub.error !== ""; width: parent.width; wrapMode: Text.Wrap; font { pixelSize: 14; weight: Font.Normal }
                    color: Theme.qsError; text: GitHub.error }
            Loader { width: parent.width; active: !page.r && page.tab === 0 && !!GitHub.user; visible: active; sourceComponent: homeTab }
            Loader { width: parent.width; active: !page.r && page.tab === 1; visible: active; sourceComponent: reposTab }
            Loader { width: parent.width; active: !page.r && page.tab === 2; visible: active; sourceComponent: workTab }
            Loader { width: parent.width; active: !page.r && page.tab === 3; visible: active; sourceComponent: noticesTab }
            Loader { width: parent.width; active: !!page.r; visible: active; sourceComponent: repoView }
        }
    }

    Component {
        id: homeTab
        Column {
            spacing: 8
            // the year, a square for each day, weeks across
            Card {
                id: yearCard
                height: yearCol.implicitHeight + 32
                Column {
                    id: yearCol
                    x: 16; y: 16; width: parent.width - 32
                    spacing: 12
                    Row {
                        spacing: 8
                        Label { id: yearN; text: GitHub.user.year; font { pixelSize: Theme.hue(46, 30); weight: Theme.hue(Font.Thin, Font.Medium) } color: Theme.qsRowInk }
                        Label { anchors.baseline: yearN.baseline; text: "contribuciones en el último año"; font { pixelSize: 14; weight: Font.Normal } color: Theme.qsRowInkDim }
                    }
            Canvas {
                id: year
                readonly property int weeks: Math.max(1, Math.ceil(GitHub.days.length / 7))
                readonly property real cell: width / weeks
                readonly property var days: GitHub.days
                readonly property color ink: Theme.qsRowInk
                readonly property color on: Theme.hue(Theme.sky, Theme.pick("#00ffb7", "#008f66"))
                readonly property bool mark: Theme.mango        // today, in orange
                onMarkChanged: requestPaint()
                width: parent.width; height: Math.ceil(cell * 7)
                onDaysChanged: requestPaint()
                onInkChanged: requestPaint()
                onOnChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    const s = cell - 1.6
                    days.forEach((v, i) => {
                        const k = v ? on : ink
                        c.fillStyle = Qt.rgba(k.r, k.g, k.b, [0.12, 0.35, 0.55, 0.78, 1][v])
                        c.beginPath()
                        c.roundedRect(Math.floor(i / 7) * cell, (i % 7) * cell, s, s, Theme.r(2.5), Theme.r(2.5))
                        c.fill()
                        if (mark && i === days.length - 1) {
                            c.strokeStyle = Theme.orange; c.lineWidth = 1.5
                            c.stroke()
                        }
                    })
                }
            }
                }
            }
            Head { text: "Lo último" }
            Rows { Repeater { model: GitHub.repos.slice(0, 4); RepoRow { required property var modelData; repo: modelData; n: Math.min(4, GitHub.repos.length); order: 1 + index } } }
        }
    }
    Component {
        id: reposTab
        Column {
            spacing: 8
            Rows { Repeater { model: GitHub.repos; RepoRow { required property var modelData; repo: modelData; n: GitHub.repos.length } } }
            Quiet { visible: !GitHub.repos.length; text: GitHub.busy ? "Cargando…" : "Sin repositorios" }
        }
    }
    Component {
        id: workTab
        Column {
            spacing: 8
            Repeater {
                model: [{ t: "Esperan tu revisión", l: GitHub.reviews, i: "rate_review" }, { t: "Tus pull requests", l: GitHub.prs, i: "merge" }, { t: "Issues", l: GitHub.issues, i: "adjust" }]
                Column {
                    id: part
                    required property var modelData
                    width: parent.width; spacing: 8; visible: modelData.l.length > 0
                    Head { text: part.modelData.t }
                    Rows { Repeater {
                        model: part.modelData.l
                        Line { required property var modelData; n: part.modelData.l.length; icon: part.modelData.i; kind: part.modelData.i === "adjust" ? "white" : "mint"; main: modelData.title
                               under: modelData.repository.nameWithOwner + " #" + modelData.number + "  ·  " + GitHub.ago(modelData.updatedAt); onTapped: page.go(modelData.url) }
                    } }
                }
            }
            Quiet { visible: page.work === 0; text: GitHub.busy ? "Cargando…" : "Nada pendiente" }
        }
    }
    Component {
        id: noticesTab
        Column {
            spacing: 8
            Rows { Repeater {
                model: GitHub.notices
                Line {
                    required property var modelData
                    n: GitHub.notices.length; kind: "white"
                    icon: ({ PullRequest: "merge", Issue: "adjust", Release: "sell", CheckSuite: "play_circle", Commit: "commit" })[modelData.subject.type] || "notifications"
                    main: modelData.subject.title
                    under: modelData.repository.full_name + "  ·  " + (GitHub.reasons[modelData.reason] || modelData.reason) + "  ·  " + GitHub.ago(modelData.updated_at)
                    side: "done"                    // read
                    onTapped: page.go(GitHub.page(modelData))
                    onSideTapped: GitHub.markRead(modelData)
                }
            } }
            Quiet { visible: !GitHub.notices.length; text: GitHub.busy ? "Cargando…" : "Sin avisos por leer" }
        }
    }
    Component {
        id: repoView
        Column {
            id: rv
            readonly property var d: GitHub.detail
            readonly property var it: page.r || ({ description: "", stargazerCount: 0, forkCount: 0, url: "", primaryLanguage: null })
            spacing: 8
            Label { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; maximumLineCount: 4; elide: Text.ElideRight
                    font { pixelSize: 15; weight: Font.Normal } text: rv.it.description || "" }
            Flow {
                width: parent.width; spacing: 6
                Chip { icon: "star"; text: rv.it.stargazerCount }
                Chip { icon: "fork_right"; text: rv.it.forkCount }
                Chip { visible: !!rv.it.primaryLanguage; dot: rv.it.primaryLanguage && rv.it.primaryLanguage.color || "#888888"; text: rv.it.primaryLanguage ? rv.it.primaryLanguage.name : "" }
                Chip { visible: !!(rv.d && rv.d.license && rv.d.license !== "NOASSERTION"); icon: "balance"; text: rv.d ? rv.d.license : "" }
                Chip { visible: !!(rv.d && rv.d.size); icon: "database"; text: rv.d ? (rv.d.size > 1024 ? (rv.d.size / 1024).toFixed(1).replace(".", ",") + " MB" : rv.d.size + " KB") : "" }
                Chip { visible: !!(rv.d && rv.d.release); icon: "sell"; text: rv.d && rv.d.release ? rv.d.release.tagName : ""; onTapped: page.go(rv.d.release.url) }
            }
            Quiet { visible: !rv.d; text: GitHub.busy ? "Cargando…" : "Sin datos" }
            Head { visible: GitHub.runs.length > 0; text: "Actions" }
            Rows { Repeater {
                model: GitHub.runs
                Line {
                    required property var modelData
                    n: GitHub.runs.length
                    readonly property bool over: modelData.status === "completed"
                    icon: !over ? "pending" : modelData.conclusion === "success" ? "check" : modelData.conclusion === "failure" ? "close" : "remove"
                    kind: over && modelData.conclusion === "success" ? "mint" : over && modelData.conclusion === "failure" ? "white" : "dark"
                    main: modelData.display_title || modelData.name || ""
                    under: (modelData.name || "") + "  ·  " + GitHub.ago(modelData.updated_at)
                    onTapped: page.go(modelData.html_url)
                }
            } }
            Repeater {
                model: rv.d ? [{ t: "Pull requests", l: rv.d.prs, i: "merge", u: "/pulls" }, { t: "Issues", l: rv.d.issues, i: "adjust", u: "/issues" }] : []
                Column {
                    id: some
                    required property var modelData
                    width: parent.width; spacing: 8; visible: modelData.l.totalCount > 0
                    Head { text: some.modelData.t + "  " + some.modelData.l.totalCount }
                    Rows { Repeater {
                        model: some.modelData.l.nodes
                        Line { required property var modelData; n: some.modelData.l.nodes.length; kind: some.modelData.i === "adjust" ? "white" : "mint"; icon: some.modelData.i; main: modelData.title
                               under: "#" + modelData.number + "  ·  " + (modelData.author ? modelData.author.login : "alguien") + "  ·  " + GitHub.ago(modelData.updatedAt); onTapped: page.go(modelData.url) }
                    } }
                    Quiet { visible: some.modelData.l.totalCount > some.modelData.l.nodes.length; text: "Ver todos en el navegador"; onTapped: page.go(rv.it.url + some.modelData.u) }
                }
            }
            Head { visible: !!(rv.d && rv.d.commits.length); text: rv.d ? "Commits en " + rv.d.branch + "  " + rv.d.total : "" }
            Rows { Repeater {
                model: rv.d ? rv.d.commits : []
                Line { required property var modelData; n: rv.d ? rv.d.commits.length : 0; icon: "commit"; main: modelData.messageHeadline
                       under: (modelData.author.user ? modelData.author.user.login : modelData.author.name || "") + "  ·  " + GitHub.ago(modelData.committedDate); onTapped: page.go(modelData.url) }
            } }
        }
    }

    // ── Pieces ──────────────────────────────────────────────────────────
    component Head: Label { leftPadding: 6; topPadding: 6; font { pixelSize: Theme.hue(12, 14); capitalization: Theme.thin ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.thin ? 2 : 0 } color: Theme.qsMintText }
    component Thick: Text {         // as in Badge.qml
        renderType: Text.NativeRendering
        font { family: Theme.icons; variableAxes: ({ "FILL": Theme.hue(0, 1), "wght": Theme.hue(300, 700), "opsz": 24 }) }
    }
    component Rows: Column { width: parent ? parent.width : 0; spacing: Theme.pick(4, -3) }     // neo: they share their line
    // a row, or a card of its own: big corners at the ends of its block (index
    // of n), it comes in after the ones before it
    component Card: Rectangle {
        id: card
        property int index: 0
        property int n: 1
        property int order: index
        property bool press: false
        property real k: 1
        width: parent ? parent.width : 0
        opacity: Math.max(0, Math.min(1, k))
        transform: Translate { y: 18 * (1 - card.k) }
        topLeftRadius: Theme.r(index === 0 || press ? 24 : 8); topRightRadius: topLeftRadius
        bottomLeftRadius: Theme.r(index === n - 1 || press ? 24 : 8); bottomRightRadius: bottomLeftRadius
        Behavior on topLeftRadius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on bottomLeftRadius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        color: press ? Theme.qsRowPress : Theme.qsTile
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        Rise { id: cardRise; item: card; order: card.order; wait: 40 }
        Connections { target: page; function onEntering() { cardRise.restart() } }
        Component.onCompleted: if (page.fresh) { k = 0; cardRise.start() }
    }
    component Quiet: Label {
        signal tapped()
        width: parent ? parent.width : 0; height: 40; horizontalAlignment: Text.AlignHCenter
        font { pixelSize: 14; weight: Font.Normal } color: Theme.qsMuted
        MouseArea { anchors.fill: parent; onClicked: parent.tapped() }
    }
    component Round: Rectangle {
        id: rk
        property string icon
        property real turn: 0
        signal tapped()
        width: 48; height: 48; radius: Theme.r(rkTap.pressed !== Theme.mango ? 24 : 16)
        Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        opacity: enabled ? 1 : 0.4
        color: rkTap.pressed ? Theme.qsRowPress : Theme.qsRow
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        Thick { anchors.centerIn: parent; text: rk.icon; font.pixelSize: 26; color: Theme.qsRowInk; rotation: rk.turn }
        MouseArea { id: rkTap; anchors.fill: parent; onClicked: rk.tapped() }
    }
    component Chip: Rectangle {
        id: chip
        property string icon
        property string text
        property color dot: "transparent"
        signal tapped()
        width: chipRow.implicitWidth + 22; height: 38; radius: Theme.r(14)
        color: Theme.qsTile
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6
            Thick { visible: chip.icon !== ""; anchors.verticalCenter: parent.verticalCenter; text: chip.icon; font.pixelSize: 19; color: Theme.qsRowInk }
            Rectangle { visible: chip.dot.a > 0; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: chip.dot }
            Label { anchors.verticalCenter: parent.verticalCenter; text: chip.text; textFormat: Text.PlainText; font.pixelSize: 13; color: Theme.qsRowInk }
        }
        MouseArea { anchors.fill: parent; onClicked: chip.tapped() }
    }
    // an icon, a line and what it is about under it
    component Line: Card {
        id: ln
        required index
        property string icon
        property string kind: "dark"
        property string main
        property string under
        property string side: ""
        signal tapped()
        signal sideTapped()
        height: 66
        press: lnTap.pressed
        Badge { id: lnIcon; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 42; icon: ln.icon; kind: ln.kind; k: ln.k; pressed: ln.press }
        Column {
            anchors { left: lnIcon.right; leftMargin: 12; right: parent.right; rightMargin: ln.side ? 62 : 14; verticalCenter: parent.verticalCenter }
            spacing: 2
            Label { width: parent.width; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.PlainText; text: ln.main; font.pixelSize: 16; color: Theme.qsRowInk }
            Label { width: parent.width; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.PlainText; text: ln.under; font { pixelSize: 12; weight: Font.Normal } color: Theme.qsRowInkDim }
        }
        MouseArea { id: lnTap; anchors.fill: parent; onClicked: ln.tapped() }
        Badge { visible: ln.side !== ""; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } icon: ln.side; size: 38; k: ln.k; pressed: sideTap.pressed
                MouseArea { id: sideTap; anchors { fill: parent; margins: -12 } onClicked: ln.sideTapped() } }
    }
    component RepoRow: Card {
        id: rr
        required index
        property var repo
        height: 70
        press: rrTap.pressed
        Badge { id: rrIcon; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 46; k: rr.k; pressed: rr.press
                icon: rr.repo.isPrivate ? "lock" : rr.repo.isFork ? "fork_right" : "book_2"; kind: rr.repo.isPrivate ? "dark" : rr.repo.isFork ? "white" : "mint" }
        Column {
            anchors { left: rrIcon.right; leftMargin: 12; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 2
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font.pixelSize: 16; color: Theme.qsRowInk
                    text: GitHub.user && rr.repo.nameWithOwner.split("/")[0] === GitHub.user.login ? rr.repo.name : rr.repo.nameWithOwner }
            Row {
                spacing: 6
                Rectangle { visible: !!rr.repo.primaryLanguage; anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 4.5
                            color: rr.repo.primaryLanguage && rr.repo.primaryLanguage.color || "#888888" }
                Label {
                    font { pixelSize: 12; weight: Font.Normal } color: Theme.qsRowInkDim
                    text: [rr.repo.primaryLanguage ? rr.repo.primaryLanguage.name : "", rr.repo.stargazerCount > 0 ? "★ " + rr.repo.stargazerCount : "",
                           rr.repo.pullRequests.totalCount > 0 ? rr.repo.pullRequests.totalCount + " PR" : "", rr.repo.issues.totalCount > 0 ? rr.repo.issues.totalCount + (rr.repo.issues.totalCount === 1 ? " issue" : " issues") : "",
                           rr.repo.pushedAt ? GitHub.ago(rr.repo.pushedAt) : ""].filter(x => x).join("  ·  ")
                }
            }
        }
        MouseArea { id: rrTap; anchors.fill: parent; onClicked: page.openRepo(rr.repo) }
    }
}
