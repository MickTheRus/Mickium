#!/bin/sh

# The main usage of this script (other than storing the clipboard items to cliphist)
# is to get a notification when an image is copied.

# Keep copied images private: per-user runtime dir, owner-only files.
umask 077
d="${XDG_RUNTIME_DIR:?}"

cat - > "$d/clipboard-image" # write the clipboard-image to a file

if cmp -s "$d/clipboard-image" "$d/prev-clipboard-image"; then # compare to old clipboard image
    exit 0
fi

notify-send "Image Copied!" "This image is copied to clipboard! <img src=\"$d/clipboard-image\">" -i "preferences-wallpaper"

cliphist store < "$d/clipboard-image" # store to cliphist

mv -f "$d/clipboard-image" "$d/prev-clipboard-image"
