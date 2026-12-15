#!/bin/dash

temp_file=$XDG_RUNTIME_DIR/i3/xsslock-state

if [ "$(cat $temp_file)" = '!dpms OFF!' ]; then
    xset s 180 120
    xset dpms 600 600 600
    echo 'dpms ON' > $temp_file
else
    xset s 0 0
    xset dpms 0 0 0
    echo '!dpms OFF!' > $temp_file
fi
