#!/bin/bash

if [ $# -ne 2 ]; then
    echo "usage: $0 <actual|-> <reference>" >&2
    exit 2
fi

actual=$1
[ "$actual" = "-" ] && actual=/dev/stdin
reference=$2

rtol=${NUMCMP_RTOL:-1e-4}
ulps=${NUMCMP_ULPS:-2}
number='^[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?$'

mantissa() {
    local m=${1#+}
    echo "${m%%[eE]*}"
}

exponent() {
    local e=0
    [[ $1 == *[eE]* ]] && e=${1#*[eE]}
    echo "${e#+}"
}

tobc() {
    echo "($(mantissa "$1") * 10^($(exponent "$1")))"
}

decimals() {
    local m f
    m=$(mantissa "$1")
    f=${m##*.}

    [[ $m == *.* ]] && echo "${#f}" || echo 0
}

close() {
    local unit
    unit="10^($(exponent "$2") - $(decimals "$2"))"

    bc <<< "
        define abs(x) {
            if (x < 0) return -x
            return x
        }

        scale = 40
        abs($(tobc "$1") - $(tobc "$2")) <= \
            $ulps * $unit + $(tobc "$rtol") * abs($(tobc "$2"))
    " | grep -q '^1$'
}

n=0
status=0

while true; do
    IFS= read -r a <&3 || [ -n "$a" ]
    enda=$?

    IFS= read -r r <&4 || [ -n "$r" ]
    endr=$?

    [ $enda -ne 0 ] && [ $endr -ne 0 ] && break

    n=$((n + 1))

    if [ $enda -ne 0 ] || [ $endr -ne 0 ]; then
        echo "numcmp: line $n: line count differs"
        exit 1
    fi

    read -ra at <<< "${a//[][,:()]/ }"
    read -ra rt <<< "${r//[][,:()]/ }"

    if [ ${#at[@]} -ne ${#rt[@]} ]; then
        printf 'numcmp: line %d: token count differs\n  got: %s\n  ref: %s\n' \
            "$n" "$a" "$r"
        status=1
        continue
    fi

    for i in "${!at[@]}"; do
        x=${at[i]}
        y=${rt[i]}

        [ "$x" = "$y" ] && continue

        if [[ $x =~ $number && $y =~ $number ]] && close "$x" "$y"; then
            continue
        fi

        printf 'numcmp: line %d: got "%s", expected "%s"\n  got: %s\n  ref: %s\n' \
            "$n" "$x" "$y" "$a" "$r"
        status=1
    done
done 3<"$actual" 4<"$reference"

exit "$status"
