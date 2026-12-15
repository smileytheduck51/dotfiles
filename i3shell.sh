#!/bin/dash
#
# default values, at the top for your convenience
def_color="#9E9E9E"
def_background="#000000"
def_border="#000000"
def_border_top=1
def_border_right=1
def_border_bottom=1
def_border_left=1
def_align="center"
def_separator=true
def_separator_block_width=9
def_markup="none"

color_degraded="#F0F072"
color_bad="#FF0000"
color_green="#00FF00"
color_purple="#CE84AD"
color_white="#FFFFFF"

main() {
    # required version header
    printf '{ "version": 1, "click_events": false }'
    # begin the endless array
    printf '['
    # send the first array of blocks for a simple loop
    printf '[]'

    while :; do
        printf ',['
        for update in \
             "s_mpc" \
            "s_disk" \
            "s_ram" \
            "s_cpu" \
            "s_wifi" \
            "s_vol" \
            "s_bat" \
            "s_dpms" \
            "s_date"
        do
            $update
            json_block
        done
        printf '{ "full_text": "" }]'
        sleep 1 & wait "$!"
        trap "continue" USR1
    done
}

s_disk() {
    local no avail use_perc

    { read -r no; read -r avail use_perc; } << EOF
        $(df --output=avail,pcent --block-size=1KB)
EOF

    avail=${avail%??????}
    [ $avail -le 10 ] && urgent=true
    full_text="/ $use_perc ($avail GB)"
}

s_wifi() {
    local name strength

    while read -r key value; do
        [ $key = "SSID:" ] && name=$value
        [ $key = "signal:" ] && strength=$value
    done << EOF
    $(iw dev wlan0 link)
EOF

    [ -z $strength ] && full_text="W: Down" || full_text=$(json_escape "W: $strength @ $name")

    if [ ${strength%????} -gt -67 ]; then
        color=$color_green
    elif [ ${strength%????} -gt -80 ]; then
        color=$color_white
    else
        color=$color_bad
    fi
}

s_vol() {
    local port vol

    if [ "$(pactl get-sink-mute @DEFAULT_SINK@)" = "Mute: yes" ]; then
        full_text="MUTED"
        color=$color_degraded
    else
        port=$(pactl list sinks | grep "Active Port: analog" | cut -d '-' -f 3)
        vol=$(pactl get-sink-volume @DEFAULT_SINK@ | awk '{print $5}')
        full_text="$port $vol"
        color=$color_white
    fi
}

s_bat() {
    local capacity status

    read -r capacity < /sys/class/power_supply/BAT1/capacity
    read -r status < /sys/class/power_supply/BAT1/status

    if [ $status = "Charging" ]; then
        full_text="CHR $capacity%"
    else
        full_text="BAT $capacity%"
    fi

    color=$color_white
    if [ $capacity -lt 10 ]; then
        urgent=true
    elif [ $capacity -lt 30 ]; then
        color=$color_bad
    fi
}

s_ram() {
    local no mem_avail num trim

    read -r no mem_avail no << EOF
        $(sed -n '3p;3q' /proc/meminfo)
EOF

    #Kibibytes to Megabytes*10
    mem_avail=$((mem_avail << 10))
    mem_avail=${mem_avail%???????}

    # evaluating color before we turn mem_avail to a float
    if [ $mem_avail -lt 100 ]; then
        urgent=true
    elif [ $mem_avail -lt 200 ]; then
        color=$color_bad
    fi

    case ${#mem_avail} in
        4) mem_avail=${mem_avail%??}.${mem_avail#??};;
        3) mem_avail=${mem_avail%??}.${mem_avail#?};;
        2) mem_avail=0.$mem_avail;;
        1) mem_avail=0.0$mem_avail;;
    esac

    full_text="ram $mem_avail GB"
}

s_cpu() {
    local no tuser tnice tsystem tiowait tirq tsoftirq tsteal tguest tguest_nice
    local tnonidle totald idled cidle ctotal cutil temp num trim

    # calculating cpu utilization
    # t prefix to ignore reserved words
    read -r no tuser tnice tsystem cidle tiowait tirq tsoftirq tsteal tguest tguest_nice < /proc/stat

    cidle=$((cidle + tiowait))
    tnonidle=$((tuser + tnice + tsystem + tirq + tsoftirq + tsteal))
    ctotal=$((cidle + tnonidle))

    totald=$((ctotal - ptotal))
    idled=$((cidle - pidle))

    ptotal=$ctotal
    pidle=$cidle

    # we need to calculate ((totald-idled)/totald)*100
    # but dash only has int math
    # so we multiply the numerator to get more precision, divide, then truncate
    cutil=$((((totald-idled)*1000)/totald))
    num=${#cutil}
    while [ $num -gt 1 ]; do trim=$trim?; num=$((n-1)); done
    cutil=${cutil%?}.${cutil#$trim}

    # reading cpu temp
    read -r temp < /sys/class/thermal/thermal_zone0/temp
    temp="${temp%???}"

    if [ $temp -ge 95 ]; then
        urgent=true
    elif [ $temp -ge 80 ]; then
        color=$color_bad
    fi

    full_text="cpu $cutil%, $temp C"
}

s_date() {
    full_text=$(date +"%a, %b%d %H:%M")
    color=$color_white
}

s_mpc() {
    short_text=$(mpc status " \[%state%\]")

    full_text=$(mpc current)
    full_text=$(json_escape "${full_text#*/}$short_text")

    color=$color_purple
}

s_dpms() {
    read -r full_text < $XDG_RUNTIME_DIR/i3/xsslock-state
    [ "$full_text" = '!dpms OFF!' ] && color=$color_degraded
}

# an example of a json block with all possible settings modified
#    {
#        "full_text": "E: 10.0.0.1 (1000 Mbit/s)",
#        "short_text": "10.0.0.1",
#        "color": "#00ff00",
#        "background": "#1c1c1c",
#        "border": "#ee0000",
#        "border_top": 1,
#        "border_right": 0,
#        "border_bottom": 3,
#        "border_left": 1,
#        "min_width": 300,
#        "align": "right",
#        "urgent": false,
#        "name": "ethernet",
#        "instance": "eth0",
#        "separator": true,
#        "separator_block_width": 9,
#        "markup": "none"
#    }

json_block() {
    #only thing that HAS to be defined is $full_text
    #everything else has default values which are defined at start of program
    printf '{ "full_text": "%s", "short_text": "%s", "color": "%s", "background" : "%s", "border": "%s", "border_top": %s, "border_right": %s, "border_bottom": %s, "border_left": %s, "min_width": "%s", "align": "%s", "urgent": %s, "name": "%s", "instance": "%s", "separator": %s, "separator_block_width": %s, "markup": "%s" },' \
    "${full_text:?}" \
    "${short_text:-$full_text}" \
    "${color:-$def_color}" \
    "${background:-$def_background}" \
    "${border:-$def_border}" \
    "${border_top:-$def_border_top}" \
    "${border_right:-$def_border_right}" \
    "${border_bottom:-$def_border_bottom}" \
    "${border_left:-$def_border_left}" \
    "${min_width}" \
    "${align:-$def_align}" \
    "${urgent:-"false"}" \
    "${name:-"undefined"}" \
    "${instance:-"undefined"}" \
    "${separator:-$def_separator}" \
    "${separator_block_width:-$def_separator_block_width}" \
    "${markup:-$def_markup}"

    #i tested with a shell script, global faster than positional vars
    unset full_text short_text color background border border_top border_right border_bottom border_left min_width align urgent name instance separator separator_block_width markup
}

json_escape() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

main "$@"

