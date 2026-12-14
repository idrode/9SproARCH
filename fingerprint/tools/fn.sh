#!/bin/sh
# fn.sh 'symbol' [maxlines]: print a function from re/gf_hal.dis, trimmed
n=$(grep -nF "<$1@@Base>:" ~/fp-re/re/gf_hal.dis | head -1 | cut -d: -f1)
[ -z "$n" ] && { echo "not found: $1"; exit 1; }
sed -n "$n,$((n+${2:-400}))p" ~/fp-re/re/gf_hal.dis | awk 'NR>1&&/^$/{exit}{print}' \
 | grep -vE 'nop$|paciasp|autiasp|\sadrp\s|"\[%s\] (enter|exit)"' | sed -E 's/<goodix::[^>]*>//;s/^ +//' | cut -c1-110
