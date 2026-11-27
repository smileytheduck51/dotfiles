#!/bin/dash
# i3 docs say never to use anything like this in the real world
# but i want to go ahead and bake in the shell scripts i've already written
# they can't tell me what to do lol

# TODO
# immediate responsiveness on dpms, mpc
#   change $refresh_i3status, handle kill signals in here
# remove local? subshell from command substitution
# parse i3bar api again. add urgent to things
# fontawesome icons?

color_good="4ACA4B"
color_degraded="#F0F072"
color_bad="#FF0000"
color_green="#00FF00"
color_purple="#CE84AD"
color_white="#FFFFFF"

main() {
    # required version header
    echo '{ "version": 1, "click_events": false }'
    # begin the endless array
    echo '['
    # send the first array of blocks for a simple loop
    echo '[]'

    # get an initial reading on cpu util
    read -r ptotal pidle << EOF
        $(cpu_util_info)
EOF

    while :; do

        cpu_util_update

        echo ',[
        { '$(s_mpc)' },
        { '$(s_disk)' },
        { '$(s_ram)' },
        { '$(s_cpu)' },
        { '$(s_wifi)' },
        { '$(s_vol)' },
        { '$(s_bat)' },
        { '$(s_dpms)' },
        { '$(s_date)'  }
        ]'
        sleep 1
    done
}

s_disk() {
    read -r trash trash trash avail use_perc trash << EOF
    $(df -H /dev/nvme0n1p5 | sed -n '2p;2q')
EOF

    full_text="/ $use_perc ($avail free)"
    color=$color_white
    echo -n '
        "full_text": "'$full_text'",
        "color": "'$color'"
    '
}

s_wifi() {
    while read -r key value; do
        [ $key = "SSID:" ] && name=$value
        [ $key = "signal:" ] && strength=$value
    done << EOF
    $(iw dev wlan0 link)
EOF

    full_text="W: $strength @ $name"

    if [ ${strength%????} -gt -67 ]; then
        color=$color_green
    elif [ ${strength%????} -gt -80 ]; then
        color=$color_white
    else
        color=$color_bad
    fi

    echo -n '
        "full_text": "'$full_text'",
        "color": "'$color'"
    '
}

s_vol() {
    if [ "$(pactl get-sink-mute @DEFAULT_SINK@)" = "Mute: yes" ]; then
        full_text="MUTED"
        color=$color_degraded
    else
        port=$(pactl list sinks | grep "Active Port: analog" | cut -d '-' -f 3)
        vol=$(pactl get-sink-volume @DEFAULT_SINK@ | awk '{print $5}')
        full_text="$port $vol"
        color=$color_white
    fi

    echo -n '
        "full_text": "'$full_text'",
        "color": "'$color'"
    '
}

s_bat() {
    read -r capacity < /sys/class/power_supply/BAT1/capacity
    read -r status < /sys/class/power_supply/BAT1/status

    if [ $status = "Charging" ]; then
        full_text="CHR $capacity%"
    else
        full_text="BAT $capacity%"
    fi

    if [ $capacity -lt 30 ]; then
        color=$color_bad
    else
        color=$color_white
    fi

    echo -n '
        "full_text": "'$full_text'",
        "color": "'$color'"
    '
}

s_ram() {
    read -r discard mem_avail discard << EOF
        $(sed -n '3p;3q' /proc/meminfo)
EOF

    #kibibytes to gigabytes
    mem_avail=$((mem_avail << 10))
    mem_avail=${mem_avail%???????}

    # evaluating color before we turn mem_avail to a float

    color=$color_good
    if [ $mem_avail -lt 200 ]; then
        color=$color_bad
    fi

    case ${#mem_avail} in
        3) mem_avail=${mem_avail%??}.${mem_avail#?};;
        4) mem_avail=${mem_avail%??}.${mem_avail#??};;
    esac

    full_text="$mem_avail gb free"

    echo -n '
        "full_text": "'$full_text'",
        "color": "'$color'"
    '
}

cpu_util_info() {
    # t prefix to ignore reserved words
    read -r unused tuser tnice tsystem tidle tiowait tirq tsoftirq tsteal tguest tguest_nice < /proc/stat

    tidle=$((tidle + tiowait))
    tnonidle=$((tuser + tnice + tsystem + tirq + tsoftirq + tsteal_))
    ttotal=$((tidle + tnonidle))

    echo $ttotal' '$tidle
}

cpu_util_update() {
    local ctotal cidle totald idled

    read -r ctotal cidle << EOF
    $(cpu_util_info)
EOF

    totald=$((ctotal - ptotal))
    idled=$((cidle - pidle))

    ptotal=$ctotal
    pidle=$cidle

    cutil=$(echo "scale = 3; (($totald - $idled)/$totald)*100" | bc)
    #this is kinda jank, but i cannot figure out why bc is being so wonky about its scale
    cutil=${cutil%'00'}
}

s_cpu() {
    local full_text color urgent temp 

    read -r temp < /sys/class/thermal/thermal_zone0/temp
    temp="${temp%???}"

    color=$color_good
    urgent="false"
    if [ $temp -ge 95]; then
        $urgent="true"
    elif [ $temp -ge 80 ]; then
        color=$color_bad
    fi

    full_text="cpu $cutil%, $temp C"

    echo -n '
        "full_text": "'$full_text'",
        "color": "'$color'",
        "urgent": "'$urgent'"
    '
}

s_date() {
    local full_text

    full_text=$(date +"%a, %b%d %H:%M")

    echo -n '
        "full_text": "'$full_text'"
    '
}

s_mpc() {
    local full_text color short_text

    short_text=$(mpc status " \[%state%\]")

    full_text=$(mpc current)
    full_text=${full_text#*/}$short_text

    color=$color_purple

    echo -n '
        "full_text": "'$full_text'",
        "short_text": "'$short_text'",
        "color": "'$color'"
    '
}

s_dpms() {
    local full_text color

    read -r full_text < $XDG_RUNTIME_DIR/i3/xsslock-state
    if [ "$full_text" = 'dpms ON' ]; then
        color=$color_good
    else
        color=$color_degraded
    fi

    echo -n '
        "full_text": "'$full_text'",
        "color": "'$color'"
    '
}

main "$@"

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
