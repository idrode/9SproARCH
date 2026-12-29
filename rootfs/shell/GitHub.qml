pragma Singleton
// The user's GitHub, for the island's page (GitHubView.qml). Everything is
// asked through the `gh` program with the session it already has (gh auth
// login): no token is read here, and nothing is kept on disk. Only asked
// while the page is open, and again after two minutes or by hand.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property var user: null         // { login, name, avatarUrl, url, followers, following, repos, year }
    property var days: []           // the contributions, a level 0..4 each, from a Sunday
    property var repos: []
    property var prs: []            // open, by the user
    property var reviews: []        // waiting for the user's review
    property var issues: []         // open, by the user or for them
    property var notices: []        // not read
    property string error: ""
    property real asked: 0          // when it was last loaded
    property int waiting: 0
    readonly property bool busy: waiting > 0

    // the repository opened, null = none
    property var repo: null         // as in `repos`
    property var detail: null       // { commits, issues, prs, release, ... }
    property var runs: []           // its latest Actions

    // ── Asking ──────────────────────────────────────────────────────────
    Component {
        id: call
        Process {
            id: proc
            property var done
            property bool out: false
            property bool gone: false
            property int code: 0
            stdout: StdioCollector { id: said; onStreamFinished: { proc.out = true; proc.end() } }
            stderr: StdioCollector { id: wrong }
            onExited: c => { code = c; gone = true; end() }
            function end() {
                if (!out || !gone) return
                root.waiting--
                let d = null
                try { d = JSON.parse(said.text || "null") } catch (e) {}
                done(code === 0, d, wrong.text)
                destroy()
            }
        }
    }
    function gh(args, done) {
        waiting++
        // timeout: without a network gh may wait for a long time
        call.createObject(root, { command: ["timeout", "20", "gh"].concat(args), done: done, running: true })
    }
    function why(text) {
        if (/auth login|HTTP 401|Bad credentials/i.test(text)) return "Sin sesión: abre la terminal y entra con gh auth login"
        if (/rate limit/i.test(text)) return "GitHub pide esperar un rato"
        return "No se pudo hablar con GitHub"
    }

    readonly property string repoFields: "name nameWithOwner description isPrivate isFork stargazerCount forkCount pushedAt url primaryLanguage{name color} issues(states:OPEN){totalCount} pullRequests(states:OPEN){totalCount}"
    readonly property string workFields: "number title url updatedAt repository{nameWithOwner}"
    readonly property string mainQuery: "{viewer{login name avatarUrl(size:160) url followers{totalCount} following{totalCount}"
        + " contributionsCollection{contributionCalendar{totalContributions weeks{contributionDays{contributionLevel}}}}"
        + " repositories(first:50,ownerAffiliations:[OWNER,COLLABORATOR],orderBy:{field:PUSHED_AT,direction:DESC}){totalCount nodes{" + repoFields + "}}}"
        + " prs:search(type:ISSUE,first:20,query:\"is:open is:pr author:@me archived:false sort:updated-desc\"){nodes{... on PullRequest{" + workFields + "}}}"
        + " reviews:search(type:ISSUE,first:20,query:\"is:open is:pr review-requested:@me archived:false sort:updated-desc\"){nodes{... on PullRequest{" + workFields + "}}}"
        + " issues:search(type:ISSUE,first:20,query:\"is:open is:issue involves:@me archived:false sort:updated-desc\"){nodes{... on Issue{" + workFields + "}}}}"
    readonly property var levels: ({ NONE: 0, FIRST_QUARTILE: 1, SECOND_QUARTILE: 2, THIRD_QUARTILE: 3, FOURTH_QUARTILE: 4 })

    function load(force) {
        if (busy || !force && Date.now() - asked < 120000) return
        asked = Date.now()
        error = ""
        gh(["api", "graphql", "-f", "query=" + mainQuery], (ok, d, text) => {
            const v = d && d.data && d.data.viewer
            if (!v) { error = why(text); asked = 0; return }
            const cal = v.contributionsCollection.contributionCalendar
            user = { login: v.login, name: v.name || v.login, avatarUrl: v.avatarUrl, url: v.url, followers: v.followers.totalCount,
                     following: v.following.totalCount, repos: v.repositories.totalCount, year: cal.totalContributions }
            days = [].concat(...cal.weeks.map(w => w.contributionDays.map(x => levels[x.contributionLevel] || 0)))
            repos = v.repositories.nodes.filter(r => r)
            const some = s => (s && s.nodes || []).filter(n => n && n.url)
            prs = some(d.data.prs); reviews = some(d.data.reviews); issues = some(d.data.issues)
        })
        loadNotices()
        if (repo) loadRepo()
    }
    function loadNotices() {
        gh(["api", "notifications?per_page=50"], (ok, d) => { if (ok && Array.isArray(d)) notices = d })
    }

    function openRepo(r) { repo = r; detail = null; runs = []; loadRepo() }
    function closeRepo() { repo = null; detail = null; runs = [] }
    function loadRepo() {
        const full = repo.nameWithOwner, at = full.indexOf("/")
        const mine = () => repo && repo.nameWithOwner === full      // still the one shown
        const work = "(first:6,states:OPEN,orderBy:{field:UPDATED_AT,direction:DESC}){totalCount nodes{number title url updatedAt author{login}}}"
        gh(["api", "graphql", "-f", "owner=" + full.slice(0, at), "-f", "name=" + full.slice(at + 1), "-f",
            "query=query($owner:String!,$name:String!){repository(owner:$owner,name:$name){description homepageUrl diskUsage licenseInfo{spdxId}"
            + " watchers{totalCount} releases(first:1,orderBy:{field:CREATED_AT,direction:DESC}){nodes{tagName publishedAt url}}"
            + " defaultBranchRef{name target{... on Commit{history(first:8){totalCount nodes{messageHeadline committedDate url author{name user{login}}}}}}}"
            + " issues" + work + " pullRequests" + work + "}}"], (ok, d, text) => {
            if (!mine()) return
            const r = d && d.data && d.data.repository
            if (!r) { error = why(text); return }
            const b = r.defaultBranchRef, h = b && b.target && b.target.history
            detail = { homepage: r.homepageUrl || "", license: r.licenseInfo && r.licenseInfo.spdxId || "", size: r.diskUsage || 0,
                       branch: b ? b.name : "", total: h ? h.totalCount : 0, commits: h ? h.nodes : [], release: r.releases.nodes[0] || null,
                       issues: r.issues, prs: r.pullRequests }
        })
        gh(["api", "repos/" + full + "/actions/runs?per_page=4"], (ok, d) => { if (mine() && ok && d) runs = d.workflow_runs || [] })
    }

    // ── What the notices are about ──────────────────────────────────────
    readonly property var reasons: ({ assign: "Te lo asignaron", author: "Es tuyo", comment: "Comentaste", ci_activity: "Actions", mention: "Te mencionan",
        review_requested: "Piden tu revisión", security_alert: "Alerta de seguridad", state_change: "Cambió de estado", subscribed: "Lo sigues",
        team_mention: "Mencionan a tu equipo", invitation: "Invitación", approval_requested: "Piden tu permiso" })
    // the API's address of a subject, as a page
    function page(n) {
        const base = n.repository.html_url, u = n.subject.url || ""
        const m = u.match(/\/(pulls|issues|commits)\/([^/]+)$/)
        if (!m) return n.subject.type === "Release" ? base + "/releases" : n.subject.type === "CheckSuite" ? base + "/actions"
                     : n.subject.type === "Discussion" ? base + "/discussions" : base
        return base + "/" + ({ pulls: "pull", issues: "issues", commits: "commit" })[m[1]] + "/" + m[2]
    }
    function markRead(n) {
        const before = notices
        notices = notices.filter(x => x.id !== n.id)
        gh(["api", "-X", "PATCH", "notifications/threads/" + n.id], ok => { if (!ok) { notices = before; error = "No se pudo marcar como leído" } })
    }

    function browse(url) { if (/^https:\/\//.test(url)) Quickshell.execDetached(["xdg-open", url]) }
    function terminal() { Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/nx769j-gh"]) }

    function ago(iso) {
        const s = Math.max(0, (Date.now() - Date.parse(iso)) / 1000)
        if (!(s >= 60)) return "ahora"
        const n = (v, one, many) => { v = Math.floor(v); return "hace " + v + " " + (v === 1 ? one : many) }
        return s < 3600 ? n(s / 60, "min", "min") : s < 86400 ? n(s / 3600, "h", "h") : s < 2592000 ? n(s / 86400, "día", "días")
             : s < 31536000 ? n(s / 2592000, "mes", "meses") : n(s / 31536000, "año", "años")
    }
}
