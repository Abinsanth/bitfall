#!/bin/bash

leave_screen() {
    printf '\e[0m\e[?1049l\e[?25h\e[?25r'
    stty "$settings" <&4
}

enter_screen() {
    stty -icanon -echo -ixon isig intr '^C' min 0 time 1 <&4 || return
    printf '\e[?25s\e[?1049h\e[0m\e[?25l'
}

suspend() {
    leave_screen
    kill -STOP "$$"
    enter_screen || exit 1
    resized=1
}

reset_column() {
    head[column]=$1
    start[column]=$(($1 < 0 ? 1 : $1 + 1))
    speed[column]=$((1 + RANDOM % 4))
    tick[column]=${speed[column]}
    length[column]=$((6 + RANDOM % (height / 2 + 1)))
    if (( word_length > length[column] && word_length <= height )); then
        length[column]=$word_length
    fi
    seed[column]=$RANDOM
}

bitfall() {
    local settings resized=1 width height column row position first trail band shade glyph frame key
    local LC_ALL=C TMOUT=0 word word_length max_word_length=16
    local -a head start speed tick length seed offsets
    local -a colors=($'\e[0;1;92m' $'\e[0;92m' $'\e[0;32m' $'\e[0;2;32m')

    if [[ ! -t 1 || ${TERM:-dumb} == dumb ]] || ! { exec 3</dev/tty 4>&1; } 2>/dev/null; then
        printf 'Bitfall requires an ANSI-compatible terminal.\n' >&2
        return 1
    fi

    while :; do
        printf '> ' || return
        if ! IFS= read -r word <&3; then
            printf '\n'
            return
        fi
        case $word in
            [Bb][Ii][Nn][Aa][Rr][Yy]) word=; break ;;
            *[![:graph:]]*) printf 'Enter a single word using printable ASCII characters.\n' >&2 ;;
            *)
                (( ${#word} <= max_word_length )) && break
                printf 'Use up to %s characters.\n' "$max_word_length" >&2
                ;;
        esac
    done
    word_length=${#word}

    settings=$(stty -g <&4) || return
    trap leave_screen EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 131' QUIT
    trap 'exit 143' TERM
    trap suspend TSTP
    trap 'resized=1' WINCH
    enter_screen || exit 1

    while :; do
        if (( resized )); then
            resized=0
            read -r height width < <(stty size <&4)
            (( height > 0 )) || height=24
            (( width > 0 )) || width=80
            for ((column = 1; column <= width; column++)); do
                reset_column "$((RANDOM % (height + 1) - height / 3 - 1))"
            done
            printf '\e[2J' || exit 1
        fi

        frame=
        for ((column = 1; column <= width; column++)); do
            (( --tick[column] > 0 )) && continue
            tick[column]=${speed[column]}
            position=$((++head[column]))
            (( position < 1 )) && continue
            trail=${length[column]}
            if (( position > height + trail )); then
                reset_column "$((-RANDOM % (height / 2 + 1)))"
                continue
            fi

            # Only draw the new head, the rows changing shade, and the old tail.
            first=${start[column]}
            offsets=(0 1 3 "$((trail - 2))" "$trail")
            for band in 0 1 2 3 4; do
                row=$((position - offsets[band]))
                (( row >= first && row <= height )) || continue
                if (( band == 4 )); then
                    shade=
                    glyph=' '
                else
                    shade=${colors[band]}
                    # Keep each glyph stable as its shade changes.
                    if (( word_length )); then
                        glyph=${word:$(((seed[column] + row) % word_length)):1}
                    else
                        glyph=$(((seed[column] * (2 * row + 1) + row * 12345) >> 7 & 1))
                    fi
                fi
                frame+=$'\e['"$row;$column"H$shade$glyph
            done
        done
        printf '%s' "$frame" || exit 1

        # The tty's inter-byte timeout paces frames on Bash 3.2, too.
        IFS= read -r key <&3 || :
        [[ $key == *$'\e'* ]] && exit 0
    done
}

bitfall
