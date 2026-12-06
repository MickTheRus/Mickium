#!/usr/bin/env bash
# Shows the system generation and whether a reboot is needed: the kernel of the
# newest system profile (also set by `nixos-rebuild boot` and autoUpgrade)
# differs from the booted one.
gen=$(readlink /nix/var/nix/profiles/system | sed -E 's/^system-([0-9]+)-link$/\1/')
booted=$(readlink -f /run/booted-system/kernel)
staged=$(readlink -f /nix/var/nix/profiles/system/kernel)

if [ -n "$booted" ] && [ -n "$staged" ] && [ "$booted" != "$staged" ]; then
  cls=reboot
  tip="NixOS generation $gen\nReboot needed: a newer kernel is staged"
else
  cls=ok
  tip="NixOS generation $gen\nUp to date"
fi

jq -nc --arg c "$cls" --arg t "$(printf '%b' "$tip")" '{text:"󱄅",class:$c,tooltip:$t}'
