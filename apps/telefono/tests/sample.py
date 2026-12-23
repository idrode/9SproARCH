#!/usr/bin/env python3
"""Fills the test history (never the real one) with made up calls and messages."""
import os, sqlite3, time
d = os.environ["NX769J_TELEFONO_DIR"]
c = sqlite3.connect(d + "/telefono.db")
now = int(time.time())
for n, inc, ago, talk, rej, seen in [("+34600111222", 1, 900, 0, 0, 0), ("+34600111222", 1, 1500, 0, 0, 0), ("600333444", 0, 5400, 372, 0, 1),
        ("+34918000111", 0, 9000, 0, 0, 1), ("+33612345678", 1, 90000, 4210, 0, 1), ("+34699888777", 1, 180000, 0, 1, 1), ("622333444", 1, 400000, 65, 0, 1), ("", 1, 2000000, 0, 0, 1)]:
    s = now - ago
    c.execute("INSERT INTO calls (number,incoming,start,answered,end,rejected,seen) VALUES (?,?,?,?,?,?,?)", (n, inc, s, s + 8 if talk else None, s + 8 + talk, rej, seen))
A = "600111222"
for k, n, t, inc, ago, st, seen in [
        (A, "+34600111222", "¿Vienes a cenar el viernes?", 1, 90000, 0, 1), (A, "+34600111222", "Sí, llevo yo el postre 🍰", 0, 89000, 2, 1),
        (A, "+34600111222", "Genial. El sitio es este: https://example.org/mapa?id=3&z=2 y hemos quedado a las nueve, pero si llegas antes tomamos algo.", 1, 4000, 0, 1),
        (A, "+34600111222", "Perfecto", 0, 3000, 2, 1), (A, "+34600111222", "Voy un poco tarde", 0, 600, 3, 1),
        ("banco", "BANCO", "Tu código de acceso es 482913. No lo compartas con nadie.", 1, 300, 0, 0),
        ("611222333", "+34611222333", "Te he dejado las llaves en el buzón", 1, 100000, 0, 1), ("22000", "22000", "Has consumido el 80 % de tus datos.", 1, 700000, 0, 1)]:
    c.execute("INSERT INTO messages (thread,number,text,incoming,time,status,seen) VALUES (?,?,?,?,?,?,?)", (k, n, t, inc, now - ago, st, seen))
c.commit()
