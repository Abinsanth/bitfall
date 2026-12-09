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

terminal_size() {
    read -r height width < <(stty size <&4)
    (( height > 0 )) || height=24
    (( width > 0 )) || width=80
}

draw_box() {
    local top=$1 left=$2
    frame+=$'\e['"$top;${left}H$border"
    frame+=$'\e['"$((top + 1));${left}H| $word |"
    frame+=$'\e['"$((top + 2));${left}H$border"
}

wait_frame() {
    local key
    IFS= read -r key <&3 || :
    if [[ $key == *$'\e'* ]]; then
        exit 0
    fi
}

flash_boxes() {
    local frame= i

    for ((i = 0; i < count; i++)); do
        draw_box "${y[i]}" "${x[i]}"
    done
    for ((i = 0; i < 3; i++)); do
        printf '\e[2J' || exit 1
        wait_frame
        wait_frame
        (( resized )) && return 1
        printf '%s' "$frame" || exit 1
        wait_frame
        wait_frame
        (( resized )) && return 1
    done
    return 0
}

bounce() {
    local box_width=$((word_length + 4)) border right bottom center_x center_y
    local count=1 limit next_count i row hit small settled=0 full_frames=0
    local visible=1 blink_ticks=5
    local -a x y dx dy

    printf -v border '%*s' "$((box_width - 2))" ''
    border=+${border// /-}+
    while :; do
        frame=
        if (( resized )); then
            resized=0
            terminal_size
            right=$((width - box_width + 1))
            bottom=$((height - 2))
            small=$((right < 1 || bottom < 1))
            frame=$'\e[2J\e[0;1;92m'
            if (( small )); then
                center_x=$((width < word_length ? 1 : (width - word_length) / 2 + 1))
                frame+=$'\e['"$(((height + 1) / 2));${center_x}H${word:0:width}"
            else
                center_x=$(((right + 1) / 2))
                center_y=$(((bottom + 1) / 2))
                count=1
                x=("$center_x") y=("$center_y")
                dx=("$((center_x == 1 || RANDOM % 2 ? 1 : -1))")
                dy=("$((center_y == 1 || RANDOM % 2 ? 1 : -1))")
                limit=$((width / box_width * (height / 3)))
                (( limit > 64 )) && limit=64
                full_frames=0
                visible=1 blink_ticks=5
                draw_box "$center_y" "$center_x"
            fi
        elif (( settled && !small )); then
            if (( --blink_ticks == 0 )); then
                frame=$'\e[2J'
                if (( !visible )); then
                    draw_box "$center_y" "$center_x"
                fi
                visible=$((!visible))
                blink_ticks=5
            fi
        elif (( !small && (right > 1 || bottom > 1) )); then
            if (( full_frames == 1 )); then
                if flash_boxes; then
                    frame=$'\e[2J'
                    draw_box "$center_y" "$center_x"
                    settled=1
                fi
            else
                hit=0
                for ((i = 0; i < count; i++)); do
                    for ((row = y[i]; row < y[i] + 3; row++)); do
                        frame+=$'\e['"$row;${x[i]}H"$'\e['"${box_width}X"
                    done
                    if (( right > 1 )); then
                        (( x[i] += dx[i] ))
                        if (( x[i] == 1 || x[i] == right )); then
                            (( dx[i] = -dx[i], hit = 1 ))
                        fi
                    fi
                    if (( bottom > 1 )); then
                        (( y[i] += dy[i] ))
                        if (( y[i] == 1 || y[i] == bottom )); then
                            (( dy[i] = -dy[i], hit = 1 ))
                        fi
                    fi
                done
                if (( full_frames )); then
                    (( --full_frames ))
                elif (( hit )); then
                    next_count=$((count * 2 < limit ? count * 2 : limit))
                    for ((i = count; i < next_count; i++)); do
                        x[i]=$((1 + RANDOM % right))
                        y[i]=$((1 + RANDOM % bottom))
                        dx[i]=$((x[i] == right ? -1 : (x[i] == 1 || RANDOM % 2 ? 1 : -1)))
                        dy[i]=$((y[i] == bottom ? -1 : (y[i] == 1 || RANDOM % 2 ? 1 : -1)))
                    done
                    count=$next_count
                    if (( count == limit )); then
                        # Keep the last generation moving briefly before settling.
                        full_frames=$((8 + RANDOM % 5))
                    fi
                fi
                for ((i = 0; i < count; i++)); do
                    draw_box "${y[i]}" "${x[i]}"
                done
            fi
        fi
        if [[ $frame ]]; then
            printf '%s' "$frame" || exit 1
        fi
        wait_frame
    done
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
    local settings resized=1 width height column row position first trail band shade glyph frame
    local LC_ALL=C TMOUT=0 word word_length max_word_length=16 bouncing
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
        bouncing=0
        case $word in
            '~`'*) word=${word:2}; bouncing=1 ;;
            [Bb][Ii][Nn][Aa][Rr][Yy]) word= ;;
        esac
        case $word in
            '')
                (( !bouncing )) && break
                printf 'Enter a word after the prefix.\n' >&2
                ;;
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
    if (( bouncing )); then
        bounce
    fi

    while :; do
        if (( resized )); then
            resized=0
            terminal_size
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
        wait_frame
    done
}

bitfall
