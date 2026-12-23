#!/usr/bin/env python3
"""A pretend modem (system bus), callaudiod and notification server (session
bus), to try the service and the windows without a phone or a network.
Orders over D-Bus: org.test.Fake.Do(what, arg), see `do()`. Prints what it is asked."""
import sys, time
import gi
from gi.repository import Gio, GLib

MM = "org.freedesktop.ModemManager1"
ROOT = "/org/freedesktop/ModemManager1"
MODEM = ROOT + "/Modem/0"
XML = """<node>
<interface name="org.freedesktop.DBus.ObjectManager"><method name="GetManagedObjects"><arg direction="out" type="a{oa{sa{sv}}}"/></method></interface>
<interface name="M.Modem.Voice"><method name="ListCalls"><arg direction="out" type="ao"/></method>
 <method name="CreateCall"><arg direction="in" type="a{sv}"/><arg direction="out" type="o"/></method>
 <method name="DeleteCall"><arg direction="in" type="o"/></method><method name="HangupAll"/><method name="HangupAndAccept"/>
 <signal name="CallAdded"><arg type="o"/></signal><signal name="CallDeleted"><arg type="o"/></signal></interface>
<interface name="M.Modem.Messaging"><method name="List"><arg direction="out" type="ao"/></method>
 <method name="Create"><arg direction="in" type="a{sv}"/><arg direction="out" type="o"/></method>
 <method name="Delete"><arg direction="in" type="o"/></method>
 <signal name="Added"><arg type="o"/><arg type="b"/></signal></interface>
<interface name="M.Call"><method name="Start"/><method name="Accept"/><method name="Hangup"/>
 <method name="SendDtmf"><arg direction="in" type="s"/></method>
 <signal name="StateChanged"><arg type="i"/><arg type="i"/><arg type="u"/></signal>
 <property name="State" type="i" access="read"/><property name="Direction" type="i" access="read"/><property name="Number" type="s" access="read"/></interface>
<interface name="M.Sms"><method name="Send"/>
 <property name="State" type="u" access="read"/><property name="PduType" type="u" access="read"/>
 <property name="Number" type="s" access="read"/><property name="Text" type="s" access="read"/><property name="Timestamp" type="s" access="read"/></interface>
<interface name="org.mobian_project.CallAudio">
 <method name="SelectMode"><arg direction="in" type="u"/><arg direction="out" type="b"/></method>
 <method name="EnableSpeaker"><arg direction="in" type="b"/><arg direction="out" type="b"/></method>
 <method name="MuteMic"><arg direction="in" type="b"/><arg direction="out" type="b"/></method></interface>
<interface name="org.freedesktop.Notifications">
 <method name="Notify"><arg direction="in" type="s"/><arg direction="in" type="u"/><arg direction="in" type="s"/><arg direction="in" type="s"/><arg direction="in" type="s"/><arg direction="in" type="as"/><arg direction="in" type="a{sv}"/><arg direction="in" type="i"/><arg direction="out" type="u"/></method>
 <method name="CloseNotification"><arg direction="in" type="u"/></method>
 <signal name="ActionInvoked"><arg type="u"/><arg type="s"/></signal></interface>
<interface name="org.gnome.evolution.dataserver.AddressBookFactory"><method name="OpenAddressBook"><arg direction="in" type="s"/><arg direction="out" type="s"/><arg direction="out" type="s"/></method></interface>
<interface name="org.gnome.evolution.dataserver.AddressBook"><method name="Open"/>
 <method name="GetContactList"><arg direction="in" type="s"/><arg direction="out" type="as"/></method><property name="Revision" type="s" access="read"/></interface>
<interface name="org.test.Fake"><method name="Do"><arg direction="in" type="s"/><arg direction="in" type="s"/></method></interface>
</node>""".replace('"M.', '"%s.' % MM)
ifaces = {i.name: i for i in Gio.DBusNodeInfo.new_for_xml(XML).interfaces}
V = GLib.Variant
sysb = Gio.bus_get_sync(Gio.BusType.SYSTEM)
ses = Gio.bus_get_sync(Gio.BusType.SESSION)
objs, n = {}, 0
fail = {"send": False, "dial": False}
notes = 0


EDS = "org.gnome.evolution.dataserver.AddressBook"
PEOPLE = [("Ana", "García", "+34600111222", 1), ("Bruno", "Costa", "+34600333444", 0), ("Clara", "Vidal", "+34 611 222 333", 0),
          ("Diego", "Romero", "622333444", 0), ("Elena", "Ñíguez", "633444555", 0), ("Taller", "Moto", "918000111", 0), ("Vera", "López", "+33612345678", 0)]


def cards():
    return ["BEGIN:VCARD\r\nVERSION:3.0\r\nUID:p%d\r\nFN:%s %s\r\nN:%s;%s;;;\r\nTEL;TYPE=CELL:%s\r\n%sEND:VCARD\r\n"
            % (i, f, l, l, f, t, "CATEGORIES:Starred\r\n" if v else "") for i, (f, l, t, v) in enumerate(PEOPLE)]


def say(*a):
    print(*a, flush=True)


def props(o):
    t = {"State": "i" if o["k"] == "Call" else "u", "Direction": "i", "PduType": "u"}
    return {k: V(t.get(k, "s"), v) for k, v in o["p"].items()}


def add(kind, p):
    global n
    n += 1
    path = "%s/%s/%d" % (ROOT, "Call" if kind == "Call" else "SMS", n)
    o = objs[path] = {"k": kind, "p": p}
    o["reg"] = sysb.register_object(path, ifaces[MM + "." + kind], method, lambda c, s, pa, i, pr: props(objs[pa])[pr], None)
    return path


def drop(path):
    o = objs.pop(path, None)
    if o:
        sysb.unregister_object(o["reg"])
        if o["k"] == "Call":
            sysb.emit_signal(None, MODEM, MM + ".Modem.Voice", "CallDeleted", V("(o)", (path,)))


def state(path, new):
    o = objs.get(path)
    if o and o["p"]["State"] != 7:
        old, o["p"]["State"] = o["p"]["State"], new
        sysb.emit_signal(None, path, MM + ".Call", "StateChanged", V("(iiu)", (old, new, 0)))
    return False


def calls():
    return [p for p, o in objs.items() if o["k"] == "Call"]


def method(conn, sender, path, iface, m, args, inv):
    global notes
    a = args.unpack()
    if m not in ("ListCalls", "List", "GetManagedObjects", "Do", "Open", "OpenAddressBook", "GetContactList"):
        say("->", m, *(a if m not in ("CreateCall", "Create", "Notify") else a[:6]))
    r = None
    if m == "GetManagedObjects":
        r = V("(a{oa{sa{sv}}})", ({MODEM: {
            MM + ".Modem": {"State": V("i", 11)},
            MM + ".Modem.Modem3gpp": {"OperatorName": V("s", "Orange F")},
            MM + ".Modem.Voice": {}, MM + ".Modem.Messaging": {}}},))
    elif m == "ListCalls":
        r = V("(ao)", (calls(),))
    elif m == "List":
        r = V("(ao)", ([p for p, o in objs.items() if o["k"] == "Sms"],))
    elif m == "CreateCall":
        p = add("Call", {"State": 0, "Direction": 2, "Number": a[0]["number"]})
        sysb.emit_signal(None, MODEM, MM + ".Modem.Voice", "CallAdded", V("(o)", (p,)))
        r = V("(o)", (p,))
    elif m == "Start":
        if fail["dial"]:
            return inv.return_dbus_error(MM + ".Error.Core.Failed", "sin red")
        state(path, 1)
        GLib.timeout_add(300, state, path, 2)
    elif m == "Accept":
        state(path, 4)
    elif m == "Hangup":
        state(path, 7)
    elif m == "HangupAll":
        for p in calls(): state(p, 7)
    elif m == "HangupAndAccept":
        for p in calls(): state(p, 4 if objs[p]["p"]["State"] in (3, 6) else 7)
    elif m in ("DeleteCall", "Delete"):
        drop(a[0])
    elif m == "Create":
        r = V("(o)", (add("Sms", {"State": 1, "PduType": 2, "Number": a[0]["number"], "Text": a[0]["text"], "Timestamp": ""}),))
    elif m == "Send":
        def done():
            if fail["send"]:
                inv.return_dbus_error(MM + ".Error.Core.Failed", "sin red")
            else:
                inv.return_value(None)
        GLib.timeout_add(400, done)
        return
    elif m in ("SelectMode", "EnableSpeaker", "MuteMic"):
        r = V("(b)", (True,))
    elif m == "Notify":
        notes += 1
        say("   aviso", notes)
        r = V("(u)", (notes,))
    elif m == "OpenAddressBook":
        r = V("(ss)", ("/book", EDS + "10"))
    elif m == "GetContactList":
        r = V("(as)", (cards(),))
    elif m == "Do":
        do(*a)
    inv.return_value(r)


def do(what, arg):
    if what == "ring":
        p = add("Call", {"State": 3, "Direction": 1, "Number": arg})
        sysb.emit_signal(None, MODEM, MM + ".Modem.Voice", "CallAdded", V("(o)", (p,)))
    elif what == "wait":
        p = add("Call", {"State": 6, "Direction": 1, "Number": arg})
        sysb.emit_signal(None, MODEM, MM + ".Modem.Voice", "CallAdded", V("(o)", (p,)))
    elif what == "theyanswer":
        for p in calls(): state(p, 4)
    elif what == "theyhang":
        for p in calls(): state(p, 7)
    elif what == "sms":
        num, text = arg.split("|", 1)
        p = add("Sms", {"State": 3, "PduType": 1, "Number": num, "Text": text, "Timestamp": time.strftime("%Y-%m-%dT%H:%M:%S+01")})
        sysb.emit_signal(None, MODEM, MM + ".Modem.Messaging", "Added", V("(ob)", (p, True)))
    elif what == "fail":
        fail[arg] = not fail[arg]
    elif what == "action":
        i, act = arg.split("|")
        ses.emit_signal(None, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "ActionInvoked", V("(us)", (int(i), act)))


sysb.register_object(ROOT, ifaces["org.freedesktop.DBus.ObjectManager"], method, None, None)
for i in ("Voice", "Messaging"):
    sysb.register_object(MODEM, ifaces[MM + ".Modem." + i], method, None, None)
ses.register_object("/org/mobian_project/CallAudio", ifaces["org.mobian_project.CallAudio"], method, None, None)
ses.register_object("/org/freedesktop/Notifications", ifaces["org.freedesktop.Notifications"], method, None, None)
ses.register_object("/org/gnome/evolution/dataserver/AddressBookFactory", ifaces[EDS + "Factory"], method, None, None)
ses.register_object("/book", ifaces[EDS], method, lambda *a: V("s", "1"), None)
ses.register_object("/", ifaces["org.test.Fake"], method, None, None)
Gio.bus_own_name_on_connection(sysb, MM, 0, None, None)
for x in ("org.mobian_project.CallAudio", "org.freedesktop.Notifications", "org.test.Fake", EDS + "10"):
    Gio.bus_own_name_on_connection(ses, x, 0, None, None)
GLib.MainLoop().run()
