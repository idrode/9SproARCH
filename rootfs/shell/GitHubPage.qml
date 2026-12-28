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
    onActiveChanged: if (active) GitHub.load(false)
    Component.onCompleted: if (active) GitHub.load(false)
    onTabChanged: flick.contentY = 0
    onRChanged: flick.contentY = 0

    width: viewWidth
    implicitHeight: flick.y + flick.height

    // ── Who, or which repository ────────────────────────────────────────
    Item {
        id: head
        width: parent.width; height: 52
        Round { id: backKey; visible: !!page.r; anchors.verticalCenter: parent.verticalCenter; icon: "arrow_back"; onTapped: GitHub.closeRepo() }
        ClippingRectangle {
            id: face
            visible: !page.r
            width: 48; height: 48; radius: Theme.r(24)
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.qsRow
            Image { anchors.fill: parent; source: GitHub.user ? GitHub.user.avatarUrl : ""; asynchronous: true; sourceSize: Qt.size(96, 96) }
        }
        Column {
            anchors { left: face.right; leftMargin: 12; right: keys.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 1
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font { pixelSize: 19; weight: Font.Bold }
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
        Repeater {
            model: [{ t: "Inicio", n: 0 }, { t: "Repos", n: GitHub.user ? GitHub.user.repos : 0 }, { t: "Pendiente", n: page.work }, { t: "Avisos", n: GitHub.notices.length }]
            Rectangle {
                required property var modelData
                required property int index
                readonly property bool on: page.tab === index
                width: (page.width - 18) / 4; height: 38; radius: Theme.r(19)
                color: on ? Theme.qsMint : tabTap.pressed ? Theme.qsRowPress : Theme.qsRow
                border { width: Theme.line(0); color: Theme.ink }
                Label { anchors.centerIn: parent; font.pixelSize: 13; color: parent.on ? Theme.qsMintInk : Theme.qsRowInk
                        text: modelData.t + (modelData.n > 0 ? "  " + modelData.n : "") }
                MouseArea { id: tabTap; anchors.fill: parent; onClicked: page.tab = index }
            }
        }
    }

    Flickable {
        id: flick
        y: head.height + (page.r ? 12 : 62)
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
            Canvas {
                id: year
                readonly property int weeks: Math.max(1, Math.ceil(GitHub.days.length / 7))
                readonly property real cell: width / weeks
                readonly property var days: GitHub.days
                readonly property color ink: Theme.qsRowInk
                readonly property color on: Theme.pick("#00ffb7", "#008f66")
                width: parent.width; height: Math.ceil(cell * 7)
                onDaysChanged: requestPaint()
                onInkChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    const s = cell - 1.6
                    days.forEach((v, i) => {
                        const k = v ? on : ink
                        c.fillStyle = Qt.rgba(k.r, k.g, k.b, [0.12, 0.35, 0.55, 0.78, 1][v])
                        c.fillRect(Math.floor(i / 7) * cell, (i % 7) * cell, s, s)
                    })
                }
            }
            Label { font { pixelSize: 13; weight: Font.Normal } color: Theme.qsMuted; text: GitHub.user.year + " contribuciones en el último año" }
            Head { text: "Lo último" }
            Repeater { model: GitHub.repos.slice(0, 4); RepoRow { required property var modelData; repo: modelData } }
        }
    }
    Component {
        id: reposTab
        Column {
            spacing: 8
            Repeater { model: GitHub.repos; RepoRow { required property var modelData; repo: modelData } }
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
                    Repeater {
                        model: part.modelData.l
                        Line { required property var modelData; icon: part.modelData.i; main: modelData.title
                               under: modelData.repository.nameWithOwner + " #" + modelData.number + "  ·  " + GitHub.ago(modelData.updatedAt); onTapped: page.go(modelData.url) }
                    }
                }
            }
            Quiet { visible: page.work === 0; text: GitHub.busy ? "Cargando…" : "Nada pendiente" }
        }
    }
    Component {
        id: noticesTab
        Column {
            spacing: 8
            Repeater {
                model: GitHub.notices
                Line {
                    required property var modelData
                    icon: ({ PullRequest: "merge", Issue: "adjust", Release: "sell", CheckSuite: "play_circle", Commit: "commit" })[modelData.subject.type] || "notifications"
                    main: modelData.subject.title
                    under: modelData.repository.full_name + "  ·  " + (GitHub.reasons[modelData.reason] || modelData.reason) + "  ·  " + GitHub.ago(modelData.updated_at)
                    side: "done"                    // read
                    onTapped: page.go(GitHub.page(modelData))
                    onSideTapped: GitHub.markRead(modelData)
                }
            }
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
            Repeater {
                model: GitHub.runs
                Line {
                    required property var modelData
                    readonly property bool over: modelData.status === "completed"
                    icon: !over ? "pending" : modelData.conclusion === "success" ? "check_circle" : modelData.conclusion === "failure" ? "cancel" : "do_not_disturb_on"
                    tint: !over ? Theme.qsMuted : modelData.conclusion === "success" ? Theme.qsMintText : modelData.conclusion === "failure" ? Theme.qsError : Theme.qsMuted
                    main: modelData.display_title || modelData.name || ""
                    under: (modelData.name || "") + "  ·  " + GitHub.ago(modelData.updated_at)
                    onTapped: page.go(modelData.html_url)
                }
            }
            Repeater {
                model: rv.d ? [{ t: "Pull requests", l: rv.d.prs, i: "merge", u: "/pulls" }, { t: "Issues", l: rv.d.issues, i: "adjust", u: "/issues" }] : []
                Column {
                    id: some
                    required property var modelData
                    width: parent.width; spacing: 8; visible: modelData.l.totalCount > 0
                    Head { text: some.modelData.t + "  " + some.modelData.l.totalCount }
                    Repeater {
                        model: some.modelData.l.nodes
                        Line { required property var modelData; icon: some.modelData.i; main: modelData.title
                               under: "#" + modelData.number + "  ·  " + (modelData.author ? modelData.author.login : "alguien") + "  ·  " + GitHub.ago(modelData.updatedAt); onTapped: page.go(modelData.url) }
                    }
                    Quiet { visible: some.modelData.l.totalCount > some.modelData.l.nodes.length; text: "Ver todos en el navegador"; onTapped: page.go(rv.it.url + some.modelData.u) }
                }
            }
            Head { visible: !!(rv.d && rv.d.commits.length); text: rv.d ? "Commits en " + rv.d.branch + "  " + rv.d.total : "" }
            Repeater {
                model: rv.d ? rv.d.commits : []
                Line { required property var modelData; icon: "commit"; main: modelData.messageHeadline
                       under: (modelData.author.user ? modelData.author.user.login : modelData.author.name || "") + "  ·  " + GitHub.ago(modelData.committedDate); onTapped: page.go(modelData.url) }
            }
        }
    }

    // ── Pieces ──────────────────────────────────────────────────────────
    component Head: Label { topPadding: 4; font.pixelSize: 13; color: Theme.qsMintText }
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
        width: 44; height: 44; radius: Theme.r(22)
        opacity: enabled ? 1 : 0.4
        color: rkTap.pressed ? Theme.qsRowPress : Theme.qsRow
        border { width: Theme.line(0); color: Theme.ink }
        Icon { anchors.centerIn: parent; text: rk.icon; font.pixelSize: 21; color: Theme.qsRowInk; rotation: rk.turn }
        MouseArea { id: rkTap; anchors.fill: parent; onClicked: rk.tapped() }
    }
    component Chip: Rectangle {
        id: chip
        property string icon
        property string text
        property color dot: "transparent"
        signal tapped()
        width: chipRow.implicitWidth + 22; height: 32; radius: Theme.r(16)
        color: Theme.qsRow
        border { width: Theme.line(0); color: Theme.ink }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6
            Icon { visible: chip.icon !== ""; anchors.verticalCenter: parent.verticalCenter; text: chip.icon; font.pixelSize: 16; color: Theme.qsRowInk }
            Rectangle { visible: chip.dot.a > 0; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: chip.dot }
            Label { anchors.verticalCenter: parent.verticalCenter; text: chip.text; textFormat: Text.PlainText; font.pixelSize: 13; color: Theme.qsRowInk }
        }
        MouseArea { anchors.fill: parent; onClicked: chip.tapped() }
    }
    // an icon, a line and what it is about under it
    component Line: Rectangle {
        id: ln
        property string icon
        property color tint: Theme.qsRowInkDim
        property string main
        property string under
        property string side: ""
        signal tapped()
        signal sideTapped()
        width: parent ? parent.width : 0; height: 58; radius: Theme.r(16)
        color: lnTap.pressed ? Theme.qsRowPress : Theme.qsRow
        border { width: Theme.line(0); color: Theme.ink }
        Icon { id: lnIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; text: ln.icon; font.pixelSize: 21; color: ln.tint }
        Column {
            anchors { left: lnIcon.right; leftMargin: 12; right: parent.right; rightMargin: ln.side ? 54 : 14; verticalCenter: parent.verticalCenter }
            spacing: 2
            Label { width: parent.width; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.PlainText; text: ln.main; font.pixelSize: 15; color: Theme.qsRowInk }
            Label { width: parent.width; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.PlainText; text: ln.under; font { pixelSize: 12; weight: Font.Normal } color: Theme.qsRowInkDim }
        }
        MouseArea { id: lnTap; anchors.fill: parent; onClicked: ln.tapped() }
        Icon { visible: ln.side !== ""; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: ln.side; font.pixelSize: 21; color: Theme.qsRowInk
               MouseArea { anchors { fill: parent; margins: -16 } onClicked: ln.sideTapped() } }
    }
    component RepoRow: Rectangle {
        id: rr
        property var repo
        width: parent ? parent.width : 0; height: 62; radius: Theme.r(16)
        color: rrTap.pressed ? Theme.qsRowPress : Theme.qsRow
        border { width: Theme.line(0); color: Theme.ink }
        Icon { id: rrIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; text: rr.repo.isPrivate ? "lock" : rr.repo.isFork ? "fork_right" : "book_2"; font.pixelSize: 21; color: Theme.qsRowInkDim }
        Column {
            anchors { left: rrIcon.right; leftMargin: 12; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 2
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font.pixelSize: 15; color: Theme.qsRowInk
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
        MouseArea { id: rrTap; anchors.fill: parent; onClicked: GitHub.openRepo(rr.repo) }
    }
}
