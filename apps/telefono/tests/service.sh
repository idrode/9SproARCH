#!/bin/bash
# The service against the pretend phone: calls and SMS from end to end.
. "$(dirname "$0")/env.sh"
bad=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "MAL  $1"; bad=1; fi; }
has() { get "$1" "$3" | grep -q -- "$2"; }
ok "sin llamadas" 'has state "\"calls\":\[\]" && has state "\"service\":true"'
ok "contactos, varias veces a la vez" 'for i in 1 2 3 4; do has contacts "Ana García" & done; wait -n && has contacts Clara'
fake ring +34600111222
ok "entrante: aviso con contestar y rechazar" 'grep -q "Notify.*Llamada entrante.*reject" $T/fake && grep -q "systemd-inhibit" $T/ran'
ok "sonando: sin audio de llamada aún" '! grep -q SelectMode $T/fake'
tel answer
ok "contestar: aceptada, audio, ventana" 'grep -q "> Accept" $T/fake && grep -q "SelectMode 1" $T/fake && grep -q -- "--llamada" $T/ran'
ok "archivo para la pantalla de bloqueo" 'grep -q "^Ana García	1[0-9]" $T/run/nx769j-call-active'
tel mute; ok "silenciar corta el códec" '[ "$(cat $T/mic)" = 0 ] && has state "\"muted\":true"'
tel speaker; ok "altavoz, y el micro sigue cortado" 'grep -q "EnableSpeaker True" $T/fake && [ "$(tail -1 $T/ran)" = "amixer -c0 cset name=TX_DEC0 Volume 0" ]'
tel dtmf 5; ok "tonos" 'grep -q "SendDtmf 5" $T/fake'
fake wait +34600999888; ok "segunda llamada" 'has state 600999888'
tel answer; ok "cuelga y contesta la segunda" 'grep -q HangupAndAccept $T/fake && has state "\"state\":4"'
fake theyhang; ok "cuelgan: audio normal, micro y altavoz devueltos" 'grep -q "SelectMode 0" $T/fake && grep -q "EnableSpeaker False" $T/fake && [ "$(cat $T/mic)" = 84 ] && has state "\"calls\":\[\]"'
ok "archivo vacío" '[ -z "$(tr -d "\n" <$T/run/nx769j-call-active)" ]'
fake ring 612345678; fake theyhang
ok "perdida: aviso y sin ver" 'grep -q "Llamada perdida" $T/fake && has calls "\"seen\":false"'
tel seen; ok "vistas" '! has calls "\"seen\":false"'
fake ring 612345679; tel hangup
ok "rechazada, no perdida" 'has calls "\"rejected\":true" && [ $(grep -c "Llamada perdida" $T/fake) = 1 ]'
fake ring 612345670; I=$(grep aviso $T/fake | tail -1 | grep -o "[0-9]*"); fake action "$I|reject"
ok "rechazar desde el aviso" '[ $(get calls | grep -o "\"rejected\":true" | wc -l) = 2 ]'
tel dial "+34 600 00 00 01"; sleep 0.4
ok "saliente" 'has state "\"state\":2" && has state +34600000001'
fake theyanswer; tel hangup; ok "saliente hablada y colgada" 'has state "\"calls\":\[\]"'
fake fail dial; tel dial 600000002; ok "fallo al marcar: no se queda colgada" 'has state "\"calls\":\[\]" && grep -q "No se pudo llamar" $T/log'
fake sms "+34600111222|Hola, código 123456"
ok "SMS: guardado, avisado y borrado del módem" 'has messages "código 123456" 600111222 && grep -q "Notify Mensajes" $T/fake && grep -q "> Delete /org" $T/fake'
tel send 600111222 "Vale"; ok "enviando, en la misma conversación" 'has messages "Vale" 600111222'
sleep 0.4; ok "enviado" 'has messages "\"status\":2" 600111222'
fake fail send; tel send 600111222 "Falla"; sleep 0.5; ok "fallo al enviar" 'has messages "\"status\":3" 600111222'
fake fail send; M=$(get messages 600111222 | grep -o '"id":[0-9]*' | tail -1 | grep -o '[0-9]*'); tel retry $M; sleep 0.5
ok "reintentar" '! has messages "\"status\":3" 600111222 && [ $(get messages 600111222 | grep -o Falla | wc -l) = 1 ]'
tel read 600111222; ok "leído" 'has threads "\"unread\":0"'
tel delete-thread 600111222; ok "borrar conversación" '[ "$(get threads)" = "('"'[]'"',)" ]'
ok "sin números ni textos en el registro" '! grep -qE "6[0-9]{8}|código" $T/log'
ok "permisos" '[ "$(stat -c %a $T/home/db/telefono.db)" = 600 ]'
[ $bad = 0 ] || { echo "--- registro"; cat $T/log; echo "--- módem"; tail -40 $T/fake; tail -5 $T/ran; }
exit $bad
