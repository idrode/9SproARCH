pragma Singleton
import QtQuick
// Numbers, times and names as they are shown.
QtObject {
    readonly property var es: Qt.locale("es_ES")
    function plain(s) { return (s || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    // "+34 600 11 22 33"; what is not a usual number stays as it is
    function number(n) {
        if (!n) return "Número oculto"
        let m = n.match(/^(\+34)?(\d{3})(\d{2})(\d{2})(\d{2})$/)
        if (m) return (m[1] ? m[1] + " " : "") + [m[2], m[3], m[4], m[5]].join(" ")
        m = n.match(/^\+33(\d)(\d{2})(\d{2})(\d{2})(\d{2})$/)
        if (m) return "+33 " + m.slice(1).join(" ")
        return n
    }
    function who(r) { return r.name || number(r.number) }
    function hour(t) { return Qt.formatDateTime(new Date(t * 1000), "HH:mm") }
    function day(t) {
        const d = new Date(t * 1000), now = new Date()
        const days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate())
                                 - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000)
        if (days === 0) return "Hoy"
        if (days === 1) return "Ayer"
        const s = days > 1 && days < 7 ? es.toString(d, "dddd")
                : es.toString(d, d.getFullYear() === now.getFullYear() ? "d 'de' MMMM" : "d MMM yyyy")
        return s.charAt(0).toUpperCase() + s.slice(1)
    }
    // for a list: the hour today, the day before
    function when(t) { const d = day(t); return d === "Hoy" ? hour(t) : d }
    function length(s) {
        const p = x => String(x).padStart(2, "0")
        const h = Math.floor(s / 3600)
        return (h ? h + ":" + p(Math.floor(s / 60) % 60) : Math.floor(s / 60)) + ":" + p(s % 60)
    }
    // a contact's letters on the keypad: "ana" -> "262"
    function t9(s) {
        return plain(s).replace(/[a-z]/g, c => "22233344455566677778889999"["abcdefghijklmnopqrstuvwxyz".indexOf(c)])
    }
    function parse(s, or) { try { return JSON.parse(s) } catch (e) { return or } }
}
