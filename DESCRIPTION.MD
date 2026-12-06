# Mickium Repo Description

Mickium is Mick's personal, standalone NixOS flake. It builds complete NixOS
systems for Mick's machines and also owns the Home Manager user environment for
`mick`.

This file is meant as a handoff map for future sessions. The README is the
short overview; this file explains what the pieces do, what is intentionally
weird, and what problems have already been solved.

## Maintenance Contract

Keep this file current with the repo. Any functional config change should
update `DESCRIPTION.MD` in the same change, even if the edit is only a short
note confirming that an existing section is still accurate.

If a future checkout is missing this file, recreate it before making further
config changes. It should summarize the host model, shared modules, Home
Manager layout, intentional weirdness, and operational gotchas.

## Mental Model

The repo is split into three main layers:

- `flake.nix` wires inputs, formatter/dev shell, and host outputs.
- `hosts/` declares concrete machines and their hardware configs.
- `modules/` defines shared NixOS system behavior.
- `home/` defines the `mick` Home Manager environment.

Most changes should happen in `modules/` or `home/`. Avoid editing generated
files in `~/.config` directly unless you are debugging; Home Manager will
usually replace them.

## Flake Inputs

`flake.nix` uses unstable `nixpkgs` as the main package set.

Important inputs:

- `nixpkgs`: main unstable package set. Hyprland comes from here too; there
  is no separate Hyprland pin (see "Hyprland Version and Plugin" below).
- `home-manager`: Home Manager integrated as a NixOS module.
- `hosts`: StevenBlack hosts blocklist module.
- `doom-emacs`: Doom Emacs source with submodules enabled.
- `nix-index-db`: command-not-found/index integration.
- `claude-desktop`, `meshcore-cli`, `codex-desktop-linux`: app/package inputs
  used by the user profile.
- `claude-god-mode`, `claude-mem`, `caveman`, `everything-claude-code`:
  non-flake sources for `home/programs/ai.nix` (Claude Code agents/hooks and
  plugin marketplaces). Bump with `nix flake update <name>`.

The dev shell includes useful Nix maintenance tools such as `alejandra`,
`deadnix`, `nil`, `statix`, and `git`.

## Hosts

Hosts are exposed through `hosts/default.nix` as lowercase flake outputs:

- `maxwell`: desktop profile. The real live Maxwell may be Arch-based, so do
  not assume the running Maxwell machine is currently this NixOS config. Its
  NixOS profile assumes a Ryzen 5800X3D plus Radeon 9070-class GPU and enables
  AMD ROCm OpenCL. Its hardware file loads AMD microcode (it used to load
  Intel microcode by mistake).
- `altar`: HP Envy x360 laptop profile. This is the actively installed laptop target.
  Its current GPU path is AMD Barcelo/Renoir-class integrated graphics, so it
  uses Mesa OpenCL/Rusticl with `RUSTICL_ENABLE=radeonsi` instead of Intel
  OpenCL or the heavier ROCm stack.
- `wortox`: Ventoy-adjacent portable system drive. Btrfs root on the `NIXOS`
  label and its own ESP mounted at `/boot` from the `NIXBOOT` label (no
  XBOOTLDR). `canTouchEfiVariables` is forced off so it never writes the host
  machine's EFI variables. Fresh installs must check those labels and
  subvolumes.

All hosts share the common module set and the same Home Manager user
configuration for `mick`.

Flake outputs are lowercase (`altar`) but `networking.hostName` is
capitalised (`Altar`), so `nixos-rebuild --flake ~/Mickium` without an
explicit `#altar` will not find the output. Always name it.

Rebuild when working locally on the machine (activates immediately):

```sh
doas nixos-rebuild switch --flake ~/Mickium#altar
```

Over SSH, stage the generation for next boot instead (no live switch):

```sh
doas nixos-rebuild boot --flake ~/Mickium#altar
```

Never run plain `nixos-rebuild` without `--flake`. It falls back to
`/etc/nixos/configuration.nix`, which on these machines is only the
installer stub (see "Known Sharp Edges").

## Shared System Modules

`modules/default.nix` imports the shared NixOS modules.

### `modules/core.nix`

Core user/system defaults:

- Creates `mick` as the main normal user.
- Sets `initialPassword` for `mick` (root has none and is locked). NixOS only applies this when
  the user is created, so it normally has no effect. But if a generation that
  does not declare `mick` is ever activated, NixOS deletes the user, and the
  next good generation recreates it with the initial password. Run `passwd`
  afterwards. Same uid (1000), so home ownership survives.
- Adds `mick` to groups needed for admin, input, virtualization, ADB, serial,
  video, and similar workflows.
- Installs system-level essentials including `android-tools`, `gitFull`, and
  `nh`.
- Replaces `sudo` with a small wrapper pointing to `doas`.
- Sets locale, console keyboard, editor/browser environment variables, and
  base shell support.
- Sets the shared NixOS `system.stateVersion` default to `26.05`.

### `modules/bootloader.nix`

Boot and kernel behavior:

- Uses the Linux Zen kernel.
- Enables `systemd-boot`.
- Limits visible systemd-boot generation entries to 5.
- Disables the systemd-boot menu editor (`editor = false`): editing the kernel
  line allows `init=/bin/sh`, a root shell with no password. Picking an older
  generation still works.
- The ESP is mounted `fmask=0077,dmask=0077` on Altar and Wortox, so
  `/boot/loader/random-seed` is not world-readable.
- Shows the boot menu for 5 seconds so older generations are reachable.
- Uses loose reverse-path filtering (`rp_filter = 2`) so Tailscale subnet
  routes and asymmetric paths are not dropped.
- Lets nixpkgs choose the correct bootloader kernel image name for the selected
  kernel package.
- Includes xpadneo support.

The systemd-boot generation limit only controls boot menu entries. It does not
delete old Nix store paths by itself.

### `modules/nix.nix`

Nix daemon and flake settings:

- Enables flakes and `nix-command`.
- Sets trusted users.
- Builds only the man pages and NixOS/info docs; `documentation.dev` and
  `doc` are off to keep the closure small.
- Enables weekly garbage collection for store paths older than 7 days.
- Does not set `keep-outputs`/`keep-derivations`: they pinned build outputs and
  `.drv` files and bloated the store (124 GB on Altar). Do not re-enable them
  unless you need offline rebuilds of dev shells.
- Pins registry/nixPath entries to the flake inputs.
- Adds `/home/mick/Mickium` as a Git safe directory in system config so
  root-driven rebuilds can evaluate the flake.
- Permits the exact insecure `ventoy` version nixpkgs currently ships. Bump the
  version string when nixpkgs bumps ventoy, or evaluation fails.
- Also permits `rider-2026.2.4` (CVE-2026-111497/114938, nixpkgs#590447),
  added 2026-11-28. Remove it once nixpkgs ships a fixed Rider.
- `system.autoUpgrade` rebuilds daily from the committed `master` of the local
  checkout (`git+file:///home/mick/Mickium?ref=master#<lowercased hostName>`),
  so uncommitted or half-edited work never becomes the next boot default. It
  uses `upgrade = false` and
  `operation = "boot"`. It honours the committed `flake.lock` and does not
  update inputs, because a root-run input update would leave root-owned files
  and lock commits in Mick's repo. Updating inputs stays a manual
  `nix flake update`.

That safe-directory bit exists because `sudo nixos-rebuild --flake` evaluates
the Git repo as root, and libgit2 rejects repos not owned by the evaluating
user unless marked safe.

### `modules/network.nix`

Networking:

- Enables NetworkManager.
- Uses randomized Wi-Fi MACs.
- Wi-Fi power saving is off (`wifi.powersave = false`). Altar's RTL8822CE
  shares its antenna between Wi-Fi and Bluetooth, and power-save bursts made
  A2DP earbuds stutter.
- Uses systemd-resolved, which forwards all lookups to the local
  `dnscrypt-proxy` (`DNS=127.0.0.1`). NetworkManager runs with `dns = "none"`
  (forced, since the resolved module sets it) so DHCP/router DNS is not pushed
  into resolved. Mullvad plain DNS is only `FallbackDNS`, used if
  dnscrypt-proxy is down. Tailscale MagicDNS still registers itself with
  resolved directly. DNSSEC validation is done by dnscrypt-proxy
  (`require_dnssec`), so resolved's own `DNSSEC` stays off.
  Even with `dns = "none"`, the router's DNS reappeared on `wlo1` after
  reconnects, so a NetworkManager dispatcher script (`clear-link-dns` in
  `modules/network.nix`) runs `resolvectl revert` on Wi-Fi/Ethernet links on
  `up`, `dhcp4-change`, `dhcp6-change`, `reapply` and `connectivity-change`.
  Check with `resolvectl dns wlo1` (should list nothing); a lookup that prints
  `-- link: wlo1` did not go through dnscrypt.
- Enables StevenBlack host blocking through the flake input. `extraHosts` is
  overridden with `mkForce` in `modules/network.nix` to rebuild the same
  blocklist minus upstream's `fe80::1%lo0 localhost` line, which libvirt's
  dnsmasq rejected as a "bad address". It mirrors the input module's logic, so
  recheck it if the `hosts` input changes how it builds `extraHosts`.
- Enables Avahi/mDNS (Avahi owns mDNS; resolved has `MulticastDNS` and `LLMNR`
  off, since LLMNR is spoofable and two mDNS responders conflict).
- Enables OpenSSH on port `2764`, key-only (`PasswordAuthentication` and
  `KbdInteractiveAuthentication` are off; `UseDns` is off to avoid
  reverse-lookup delays). Keep a working key in `authorizedKeys` before
  activating.
- Opens firewall port `2764`.
- Opens KDE Connect TCP/UDP range `1714-1764` on `tailscale0` only. LAN
  discovery no longer works; add devices by their Tailscale IP in KDE Connect.
  The daemon comes from Home Manager (`services.kdeconnect`). Do not enable
  NixOS `programs.kdeconnect`: it opens the ports on every interface.

SSH should not be expected on port 22 for these NixOS hosts.

### `modules/security.nix`

Security/authentication:

- Enables `doas` with passwordless `wheel`. The rule uses `keepenv` but strips
  `XDG_CACHE_HOME`, `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME` and
  `XDG_BIN_HOME` via `setEnv = ["-…"]`, so root's Nix uses `/root` instead of
  mick's cache (see Known Sharp Edges).
- Disables sudo.
- Enables `pcscd` and YubiKey/U2F packages.
- Enables GNOME Keyring as the desktop Secret Service (`org.freedesktop.secrets`).
  The NixOS module adds unlocking/startup to the `login` PAM stack, which Ly
  delegates to. Use the login password as the login keyring password for
  automatic unlocking; fingerprint/U2F-only login cannot supply that password
  and may require unlocking the keyring manually in Seahorse. SSH keys are
  served by gpg-agent (`enableSshSupport` in `home/programs/default.nix`), so
  `programs.ssh.startAgent` is off and `services.gnome.gcr-ssh-agent` is
  disabled; neither would be used. Home Manager's `set-SSH_AUTH_SOCK` service
  gets `GNUPGHOME` set to the custom gpg homedir, otherwise `gpgconf` reports a
  socket path that does not exist.
- Enables `programs.ydotool` (daemon + `ydotool` group, which mick is in) for
  the Super+Shift+T spam-shift script.
- Enables PAM U2F with auth file:

```text
/home/mick/.config/Yubico/u2f_keys
```

- Wires `gtklock` and `hyprlock` into the normal login PAM stack.
- Enables fail2ban and dnscrypt-proxy (with caching; see the network section).

Security keys are accepted through PAM U2F as `sufficient`, so touching the
key is enough for login (Ly uses the `login` stack), polkit, `su` and the lock
screens, and the password still works as a fallback. The key file is
`home/security/yubico/u2f_keys`, installed by Home Manager. `origin` and `appid`
are fixed to `pam://mickium` in `modules/security.nix`; pam_u2f otherwise ties a
registration to `pam://<hostname>`, which made the old entry fail with "Device
for this keyhandle is not present" on a key registered elsewhere. A key must be
registered for that origin:

```sh
nix shell nixpkgs#pam_u2f -c pamu2fcfg -u mick -o pam://mickium -i pam://mickium > ~/new_u2f_key
```

It asks for the key's FIDO2 PIN, then a touch. Put the output line in
`u2f_keys` (add a second line for a backup key with `pamu2fcfg -n`). To test
without logging out, create a throwaway `/etc/pam.d/u2ftest` containing
`auth required <pam_u2f.so> authfile=... origin=pam://mickium appid=pam://mickium cue`
and run `pamtester u2ftest mick authenticate`; delete the file afterwards. A
bare touch while nothing is waiting makes the key type a one-time code instead.
Because the key replaces the password step, logging in with only the key does
not unlock the GNOME Keyring.

At the Ly login screen `cue` text is never displayed, and nothing starts until
you press Enter: Ly only runs PAM then. Select the user, press Enter (the
password field can be empty or contain anything, because the key is
`sufficient` and the password is not checked once the touch succeeds), then
touch the key when it blinks. Touching before Enter just makes the key type a
one-time code. If the key is not touched, the stack falls through to the
password check, so typing the real password and pressing Enter still works.

### `modules/desktop.nix`

Desktop services and hardware:

- Enables Ly as the display manager, with
  `services.displayManager.logToJournal = false`. Ly runs every session,
  including its "shell" session, through the NixOS `xsession-wrapper`. With
  journal logging on, the wrapper re-execs itself under `systemd-cat`, so fish's
  prompt and output go to the journal and the tty shows only a blinking cursor.
  With it off, Hyprland's startup output goes to Ly's session log instead of
  `journalctl -t xsession`.
- Enables `programs.nix-ld` for generic Linux binaries downloaded at runtime
  by Claude Desktop (notably its Claude Code executable). Without the standard
  ELF loader compatibility, those binaries exit with code 127 and the NixOS
  "Could not start dynamically linked executable" message.
- Enables Hyprland through a wrapper that clears inherited ambient
  capabilities before the compositor starts user apps. The NixOS Hyprland
  module gives `Hyprland` a `cap_sys_nice` security wrapper, and NixOS now
  refuses wrapper targets that are scripts, so the wrapper must be built with
  `makeBinaryWrapper` (an ELF). It runs
  `capsh --noamb -- -c 'exec "$0" "$@"' <real Hyprland>`.
- Enables dconf, Steam, PipeWire, portals, printing,
  fingerprint support, power services, GVFS, upower, fstrim, atd, and seatd.
- PipeWire has no JACK layer: `services.pipewire.jack.enable` is deprecated
  (it set a global `LD_LIBRARY_PATH`) and nothing here uses JACK. If an app
  needs it, add `pkgs.pipewire.jack` and run it with `pw-jack <app>`.
- `thermald` is enabled only on Intel hosts (it follows
  `hardware.cpu.intel.updateMicrocode`); on AMD it exits with "Unsupported cpu
  model or platform". All three hosts are currently AMD.
- The RTC is kept in UTC (`time.hardwareClockInLocalTime = false`). Local-time
  RTC made timesyncd skip RTC writes, so Altar's hardware clock drifted to 2023
  and every boot started with a wrong clock until the saved timestamp loaded.
- Unprivileged user namespaces (needed by Steam pressure-vessel, Heroic,
  DaVinci Resolve and other Bubblewrap/FHS runtimes) are on by default on the
  Zen kernel. `security.unprivilegedUsernsClone` was removed upstream, so do
  not re-add it.
- Caps journald disk usage via `services.journald.settings.Journal`
  (`extraConfig` was removed upstream) and enables udisks2 for user-drive
  mounting. The D-Bus keyring prompter comes from `gcr_4`; plain `gcr` was
  removed from nixpkgs.
- Enables Tailscale and starts a login helper service that runs:

```sh
tailscale up --accept-dns --accept-routes --operator=mick --timeout=0s
```

- Enables GeoClue2 for the Waybar weather module: Wi-Fi positioning through
  BeaconDB (the nixpkgs default provider) with IP-geolocation fallback. The
  modem (3G, CDMA) and network-GPS (NMEA over Avahi) sources are off; a network
  NMEA feed could spoof the location. Only the demo `where-am-i` tool
  (`geoclue-where-am-i`) is allowed, as a non-system app. The weather script
  asks it only when the Wi-Fi network changes or its cached fix is over six
  hours old, and falls back to the fixed location in `weather-location.json`.
- Configures lid/power handling through logind. The shared default is plain
  `suspend` (`lib.mkDefault`), because Maxwell and Wortox have no swap and boot
  with `nohibernate`, and logind refuses an action it cannot perform. Altar
  overrides all four handlers to `suspend-then-hibernate` in `altarSwap`.
  `HibernateDelaySec` lives only in sleep.conf (`modules/core.nix`); logind
  ignores it.
- Enables a monthly btrfs scrub (only on hosts with a btrfs filesystem, so not
  Maxwell), `smartd` drive-health alerts as desktop notifications, and `fwupd`
  for firmware updates (`fwupdmgr get-updates`, then `fwupdmgr update`).
- Sets CPU governor policy to `performance` while charging/AC-powered (max
  performance 100%, boost on) and `powersave` on battery (max 30%, boost off).
  TLP is the only power tool: auto-cpufreq and powertop auto-tune were removed
  because they fought TLP over governors and USB autosuspend.
- Altar has a 16 GiB swapfile at `/swap/swapfile`, in a nested btrfs
  subvolume created once with `doas btrfs subvolume create /swap` (before the
  first rebuild that adds it). It is the hibernate target for
  suspend-then-hibernate. Resume is configured in `hosts/default.nix`:
  `boot.resumeDevice` is the root filesystem UUID and `resume_offset=33056037`
  is in `boot.kernelParams` (from
  `doas btrfs inspect-internal map-swapfile -r /swap/swapfile`). If the
  swapfile is ever recreated or resized, re-read the offset and update it
  before hibernating; a wrong offset loses the image.
  `security.protectKernelImage` (on in `modules/security.nix`) adds the
  `nohibernate` kernel parameter, so Altar overrides it to `false` in the same
  module; Maxwell and Wortox keep it on.
- Leaves Bluetooth available on battery and startup; TLP should not rfkill it.
- Enables graphics/32-bit graphics support and the shared font set.
- Host-specific GPU compute is layered in `hosts/default.nix`: Altar uses
  Mesa OpenCL/Rusticl for its AMD integrated GPU, while Maxwell enables AMD
  ROCm OpenCL for the Radeon 9070-class desktop GPU.

### `modules/bluetooth.nix`

Bluetooth:

- Enables BlueZ.
- Sets FastConnectable, JustWorksRepairing, device privacy, a controller class,
  and BLE connection interval hints for xpadneo/Xbox controller stability.
- Leaves BlueZ userspace HID disabled so Bluetooth controllers are handled by
  the kernel HID stack/xpadneo. If only D-pad input works in games, confirm
  this setting has not been flipped back on.
- Leaves BlueZ experimental profiles disabled; they were causing noisy RAP/BAP
  failures around Xbox controller connection attempts.
- Disables the user `telephony_client` service as a workaround for the known
  nixpkgs/Bluetooth telephony issue.

### `modules/containers.nix`

Containers and virtualization:

- Enables Podman with Docker compatibility and Docker socket compatibility.
- Enables libvirt/QEMU/KVM. Guests run as the unprivileged `qemu-libvirtd`
  user (`qemu.runAsRoot = false`), not root.
- Includes OVMF and swtpm support.
- Installs/uses `virtiofsd`.
- Enables SPICE USB redirection.

## Home Manager

`home/default.nix` is the Home Manager entrypoint for user `mick`.

The Home Manager tree owns desktop config, shell config, editor config, apps,
themes, SSH client config, Wayland config, and user packages.

`home/default.nix` sets the shared Home Manager `home.stateVersion` to `26.05`.
It imports nix-index integration, the Codex Desktop Linux Home Manager module,
and the repo-owned `home/security`, `home/shell`, `home/programs`, and
`home/wayland` trees.

## Wayland, Hyprland, and Waybar

Main files:

- `home/wayland/default.nix`: shared Wayland packages and session variables.
- `home/wayland/hyprland.nix`: generates and links Hyprland config.
- `home/wayland/hypr-config/`: source Hyprland config tree.
- `home/wayland/waybar.nix` and `home/wayland/waybar-config/`: Waybar (see
  "Waybar (BlackNode-based)" below).

Home Manager generates `~/.config/hypr/hyprland.lua` and links the companion
Lua modules into the same directory. Edit the source in
`home/wayland/hypr-config/`. Hypridle and Hyprlock retain their own `.conf` files.
Pyprland provides the Super+P terminal scratchpad using `~/.config/pypr/config.toml`.

Before the first activation, if `~/.config/hypr/hyprland.lua` is an unmanaged
file from Hyprland's default setup, move it to a backup path so Home Manager
can link its generated config.

Host-specific monitor layouts live here:

- `home/wayland/hypr-config/monitors/Altar.lua`
- `home/wayland/hypr-config/monitors/Maxwell.lua`
- `home/wayland/hypr-config/monitors/default.lua`

### Hyprland Version and Plugin

Hyprland comes straight from main `nixpkgs` (0.57.2 as of the 2026-11-28
lock). Per-monitor workspaces use the
[split-monitor-workspaces Lua package](https://github.com/zjeffer/split-monitor-workspaces).
`home/wayland/hyprland.nix` adds the pinned package's store directory to
Lua's module search path. When the Hyprland minor version changes, update
the package's `rev` and `hash` from its matching release branch.

`hyprland.lua` enables ten persistent workspaces per monitor.
`conf/keybinds.lua` uses the package API to focus and move windows between
them. Waybar scroll cycles through the current monitor's workspaces via
`hyprctl eval`. Super+Shift+V toggles floating for the windows currently
on the active workspace.
Super+Shift+L and Super+Alt+L both lock the screen (`loginctl lock-session`);
Super+Shift+L used to move the window right, so that move has no binding now.

Validate config changes against the built Hyprland before rebooting:

```sh
Hyprland --verify-config -c ~/.config/hypr/hyprland.lua
```

### Wallpaper

Wallpaper is set with `awww`.

The baked source wallpaper is:

```text
home/wayland/hypr-config/Wallpaper.jpeg
```

Home Manager links it to:

```text
~/.config/hypr/Wallpaper.jpeg
```

The wallpaper helper still has an old filename in the Rofi module, but it uses
`awww` internally. If wallpaper is blank, check that `awww-daemon` is running
and that `~/.config/hypr/Wallpaper.jpeg` exists. `autostart.lua` starts
`awww-daemon` and the helper script together, so the script waits up to five
seconds for the first daemon before starting one itself; otherwise the second
daemon crashed on the bound socket and dumped core at every login.

### Lock and Lid Behavior

The config includes `hyprlock` and `hypridle`.

Expected behavior:

- Manual lock is bound in Hyprland config.
- `hypridle`: lock at 9 min (`loginctl lock-session`), screen off at 10 min,
  suspend at 15 min. It also locks before any sleep.
- Lid close is handled by systemd-logind: suspend-then-hibernate on Altar,
  plain suspend on Maxwell and Wortox.
- The polkit agent is Home Manager's `services.hyprpolkitagent`, and clipboard
  text history is `services.cliphist` (images are stored by
  `scripts/image-copy-notify.sh`, which also sends the notification).

### Waybar (BlackNode-based)

The bar is the Waybar config from BlackNode (github.com/zhaleff/BlackNode, MIT;
its licence is kept in `home/wayland/waybar-config/LICENSE-BlackNode`), adapted
for NixOS. `home/wayland/waybar.nix` installs the files in
`home/wayland/waybar-config/` into `~/.config/waybar` (config, `Layouts/`,
`Modules/`, `Scripts/`, `style.css`, `colors.css`) and adds the tools they call
(`jq`, `psmisc`, `wlogout`, and a `waybar-weather` wrapper). Edit the repo copy
and restart Waybar with Super+Shift+R; changes to `~/.config/waybar` itself do
not stick.

Layout: left the OS icon, workspaces (numbers 1 to 10, with the second
monitor's 11 to 20 shown as 1 to 10), a privacy and status block, and the NixOS
block; centre the idle inhibitor (the coffee cup: toggles lock/sleep) and the
clock; right network, Bluetooth, brightness and battery, media, weather, tray,
and the notification and power buttons. The bar is 28px high with no vertical
block padding; BlackNode's 0.8em padding made 42px blocks. Colours come from
`colors.css`, a fixed Catppuccin Mocha palette with a maroon accent (BlackNode
generates this file with matugen from the wallpaper; its template is in its
repo). The font is Iosevka Nerd Font at the regular weight: `font-weight: 600`
made fontconfig pick Iosevka Heavy.

Changes from upstream:

- The pacman and AUR update counters are replaced by `custom/nixos` (system
  generation, red when the running kernel differs from the booted one) and
  `custom/nixPackages` (store paths in the system and user profiles).
- `notDisturb.sh` uses SwayNC (`swaync-client`) instead of dunst. The
  notification button next to power opens the SwayNC panel (right-click toggles
  do-not-disturb).
- A tray block was added; upstream has none.
- The power button runs `~/.config/hypr/scripts/power-menu.sh`. `wlogout` was
  missing from the PATH before this, so the old power button did nothing.
- Network and Bluetooth clicks open `nmtui` and `bluetoothctl` in kitty instead
  of rofi scripts that do not exist here. The firewall check also recognises
  the NixOS `firewall` service.
- Weather (`Scripts/weather/script.py`): Fahrenheit, mph and inches. The
  upstream script looked up the IP address through `ip-api.com` (plain HTTP)
  and `ipapi.co` on every refresh; this one asks GeoClue instead (see the
  `geoclue2` entry under `modules/desktop.nix`), and only when the Wi-Fi network
  changes or its cached fix is over six hours old. Fallbacks: the last cached
  fix, then `weather-location.json`. The fix is city-level (about 26 km from the
  IP fallback when BeaconDB does not know the nearby access points). There is
  no place name because Open-Meteo has no reverse geocoding; the tooltip shows
  coordinates. The forecast request still tells Open-Meteo your IP and
  coordinates.
- The media block reads MPRIS through `playerctl`. MPD is not an MPRIS player,
  so `services.mpd-mpris` (Home Manager) bridges it, and the buttons then
  control whichever player is active.
- The battery module has a charging state, and the brightness icon shows the
  percentage on hover.

### Rofi control center

`home/programs/rofi-control/` is a set of rofi menus ported from BlackNode
(github.com/zhaleff/BlackNode, MIT), installed to `~/.config/rofi/control/` by
`home/programs/rofi.nix` and opened with Super+Shift+E. The old emoji menu,
its plugin need and its keybind were removed. `scripts/launcher.sh` lists the
menus: WiFi, Bluetooth, Audio, Music,
Monitor, Keyboard Layout, Screenshots, Record Screen, and three entries that
open this config's own menus (Clipboard, Wallpaper, Session). Wallpaper
reapplies `Wallpaper.jpeg`; there is no thumbnail picker. Every BlackNode
submenu has a Back entry that returns to the launcher. The WiFi menu connects
to open networks without a password prompt and handles SSIDs containing `:`.

Changes from upstream: screenshots are saved to `~/Pictures/Screenshots` and
copied to the clipboard (upstream needs `satty`); the keyboard menu lists the
layouts from `kb_layout` in `hyprland.lua` (`us,ru`); the Monitor menu applies
changes through the Hyprland Lua API; Record Screen needs `wf-recorder`,
now installed; and the colours come from `colors.rasi`, a fixed
Catppuccin Mocha palette with a maroon accent (upstream generates it with
matugen). Not ported: Pomodoro (needs `pomodoro-cli`, not in nixpkgs, and was
dropped), Notification (dunst), Reload, Bookmarks, Shortcuts, What's New
(fetches from GitHub), Package (pacman/yay) and the wallpaper picker.

The app launcher (Super+R, `rofi/menus/drun.sh`) uses the same `submenu.rasi`
theme with icons on and plain app names, which is also what BlackNode's own
launcher does; the old `drun.rasi` theme was removed. The palette is Catppuccin
Mocha with the maroon accent, matching the GTK and Qt themes.

Themes: `themes/presets/submenu.rasi` is the centred list the launcher and most
menus use, and `submenu-bottom.rasi` is a horizontal strip at the bottom of the
screen (Screenshots and Music). BlackNode also has `wallselect.rasi`, a
full-width row of large wallpaper thumbnails; it is not installed, because the
existing wallpaper menu (`rofi/menus/swww.sh`) does that job.

Blur: rofi 2.x on Wayland draws its window inside a transparent layer surface
that can be as large as the output, so the `rofi` layer rule in
`conf/rules.lua` sets `ignore_alpha = 0` next to `blur`. Without it Hyprland
blurs the entire surface, which means the whole screen, not just the menu.
`dim_around` still dims the rest of the screen on purpose.

The WiFi menu passes the password to `nmcli` on its command line, where other
local processes can briefly see it. It is as upstream wrote it.

## Theming

GTK and Qt theming are configured separately.

Relevant files:

- `home/programs/gtk.nix`
- `home/programs/qt.nix`

GTK uses a Catppuccin Mocha Maroon theme derivation and sets `GTK_THEME`,
GNOME interface dconf values, icons, cursors, and fonts.

Qt uses qtct/qt5ct/qt6ct-style configuration with Catppuccin colors.

If KDE Connect or GTK apps look wrong while Qt apps look correct, start with
`home/programs/gtk.nix`.

## Shell, Terminal, and SSH

The terminal setup is Kitty-only. Foot and Zellij were intentionally removed.

Shell/editor behavior:

- Fish is the main interactive shell.
- Home Manager shell integrations should target Fish; stale Zsh integrations
  are intentionally disabled.
- Common aliases also exist for other shell contexts.
- `v`, `vi`, `vim`, `nvim`, and `e` alias to:

```sh
emacs -nw
```

SSH client config is generated from Nix. The desired hosts include:

- `github.com` on port 22.
- `montanamesh` on port 2764 with `~/.ssh/montanamesh`.
- `Wormhole` on port 2764 with `~/.ssh/Wormhole`.
- `Maxwell` on port 2764 with `~/.ssh/Personal_Computers`.
- `Altar` on port 2764 with `~/.ssh/Personal_Computers`.
- `Wortox` on port 2764 with `~/.ssh/Personal_Computers`.

The NixOS OpenSSH server also listens on port 2764.

## Doom Emacs

Main files:

- `home/shell/emacs.nix`
- `home/shell/doom/init.el`
- `home/shell/doom/config.el`
- `home/shell/doom/packages.el`
- `home/shell/doom/snippets/.keep`

Doom is intentionally handled differently from a normal read-only Nix source.
The activation script copies the pinned Doom source into writable
`~/.config/emacs` because Doom writes state under its own tree. It also copies
the bundled Doom module tree when needed.

On a Doom input change, activation replaces the Doom source but carries
`.local/` (straight repos, history, workspaces) over, so a Doom bump does not
re-download every package.

Doom sync is not part of activation. Activation runs at boot before Wi-Fi is
up and `home-manager-mick` blocks logins while it runs, and the first boot-time
sync left an empty straight.el clone that broke every later sync. Instead the
`doom-sync` user service waits for the network (`nm-online`, up to 2 min),
moves aside any straight repo with no commits, runs `doom profile sync --all`
and `doom sync`, and on success writes
`~/.config/emacs/.local/mickium-doom-synced-<doom rev>`. `emacs.service` wants
and orders after `doom-sync`, and has `ConditionPathExists` on that marker, so
the daemon starts only once Doom is initialised instead of crash-looping into
`start-limit-hit`. A Doom bump changes the marker name, so sync runs again
before the next daemon start. Check it with
`journalctl --user -u doom-sync`.

Known fixes already applied:

- Doom input uses submodules.
- Doom module tree is copied into the writable config.
- The renamed dashboard module is `:ui dashboard`, not the older name.
- Snippets directory is present so modules expecting snippets do not crash.

If Doom breaks again, useful checks:

```sh
doom doctor
doom sync
emacs -nw
```

If sync reports a missing `.local/straight/repos/straight.el/straight.el`,
inspect that checkout first. An interrupted bootstrap can leave only `.git`
with no commits; Doom sees the directory and skips downloading it again.
Move that incomplete checkout aside as a backup, then run `doom sync` as
`mick` to retry the bootstrap. After a successful sync, recover a daemon that
hit systemd's restart limit with `systemctl --user reset-failed emacs` and
`systemctl --user restart emacs`. The `doom-sync` service does the
move-aside step itself; `systemctl --user start doom-sync emacs` retries.

On Altar, Doom was verified to load with dired and dashboard available after
the previous fixes.

## User Packages and Tools

Package groups are mostly under:

- `home/programs/packages.nix`
- `home/programs/games.nix`
- `home/programs/media.nix`
- `home/shell/cli.nix`

Notable tools:

- Android/phone: `android-tools`, `scrcpy`, KDE Connect.
- Git: `gitFull`, `gh`, `lazygit`.
- Virtualization: QEMU/KVM/libvirt, OVMF, swtpm, `virtiofsd`.
- Minecraft: Prism Launcher, plus `jdk17`/`jdk21` in `games.nix` for
  per-instance Java selection. The JDKs are linked separately at
  `~/.local/share/java/jdk17` and `~/.local/share/java/jdk21` to avoid binary
  collisions in the Home Manager package environment. `jdk22` was requested
  but nixpkgs dropped it upstream (short-lived non-LTS release, no longer built
  or available as a Temurin binary); `jdk21` (current LTS) stands in for it.
- JetBrains: Rider.
- AI CLIs: `claude-code` (the `claude` CLI) and `codex`, both from nixpkgs
  in `home/programs/ai.nix` (see "AI CLIs and Claude God Mode"). Self-updates
  do not apply; versions move with `nix flake update`.
- Gaming/Wine: Steam, Heroic Games Launcher, Bolt Launcher,
  `wineWow64Packages.stableFull`, `winetricks`, and controller diagnostics
  through `evtest`/`jstest-gtk`.
- Media/audio: MPD with `rmpc`/`mpc`, mpv, imv, yt-dlp, `playerctl`,
  `playerctld`, qpwgraph, pavucontrol, pamixer, pulsemixer, and PulseAudio
  client tools for `pactl`. The system audio server is still PipeWire with
  PulseAudio compatibility, not the PulseAudio daemon. DaVinci Resolve is
  wrapped with `QT_QPA_PLATFORM=xcb` because the bundled Qt build does not
  include a Wayland platform plugin; `clinfo` is installed for checking GPU
  compute/OpenCL availability.
- Creative/media apps: Blender, Inkscape, Krita, DaVinci Resolve, Equibop.
- Electronics/PCB design: KiCad, including the standard library set provided
  by the nixpkgs `kicad` package.
- Credentials: Seahorse manages GNOME Keyring. Claude Desktop is launched
  with `CLAUDE_PASSWORD_STORE=gnome-libsecret` so Electron selects the Secret
  Service backend under Hyprland. Brave gets the equivalent
  `--password-store=gnome-libsecret` via `commandLineArgs` in
  `home/programs/browser.nix`. Missing keyring support previously produced
  `safeStorage` errors and prevented session persistence. These changes require
  activating the new system generation and a fresh login before testing.
- Radio programmers: the RT Systems V5 programmers for the TH-D75, BTECH
  DMR-6X2 Pro and AnyTone AT-D578UV run under Wine from one shared prefix,
  `~/.local/share/wine-radio/rtsystems` (not managed by Nix). The RT installers
  hang under Wine, so the prefix was built by installing them in a Windows 10
  VM (libvirt `radio-win10`, disk `/var/lib/libvirt/images/radio-win10.qcow2`)
  and copying the result out. The recipe, if the prefix is ever lost:
  - Copy `C:\RT Systems V5`, `C:\ProgramData\RT Systems V5`, and
    `C:\Program Files (x86)\Common Files\RT Systems V5` from the VM disk into
    the prefix's `drive_c`, and import `HKCU\Software\RT Systems V5`.
  - Copy `FPSPRU80.ocx`, `MSMASK32.OCX` and `mfc42u.dll` from the VM's
    `SysWOW64` into the prefix's `syswow64`, then register the two OCX files and
    `CommonData_V5.dll` with `wine C:\windows\syswow64\regsvr32.exe`.
  - The program's `.ddt` licence file is bound to the VM's C: volume serial, so
    write `7EEB2BB3` to `drive_c/.windows-serial`.
  - Map the cables: `HKLM\Software\Wine\Ports` has `Com3=/dev/ttyACM0` (TH-D75),
    `Com4=/dev/ttyUSB0` and `Com5=/dev/ttyUSB1` (FTDI cables). In the port dialog
    tick "Show all ports". Your user is in `dialout`, so no udev rule is needed.
  `home/programs/radio.nix` adds launchers (`rt-thd75`, `rt-dmr6x2pro`,
  `rt-atd578`), menu entries and file associations for `.THD75`/`.d75`,
  `.DMR6X2Pro` and `.ATD578`. Only the TH-D75 has been tested against a radio.
  `rt-thd75` also waits up to 60 s for the radio (`/dev/serial/by-id/usb-JVCKENWOOD_TH-D75-*`),
  sends a notification if it is missing, and points Wine's `Com3` at the real
  tty before starting, so it no longer depends on `ttyACM0` being the right
  name. Opening a saved file or setting `RT_NO_RADIO=1` skips the wait for
  offline editing.
- Radio/APRS/serial/mesh: `direwolf`, `chirp` (radio programming), YAAC, `gpsbabel`, MeshCore CLI,
  Meshtastic tools, and serial helpers such as `cutecom`. `ax25-tools` is
  commented out in `home/programs/packages.nix`: it fails to build in nixpkgs
  2026-10-20 because `linux/hdlcdrv.h` is gone from the kernel headers.
  Re-enable it when nixpkgs fixes it.
- MeshCore: `meshcore-cli` comes from its flake input, while the `meshcore`
  Python library is packaged locally from PyPI in `packages.nix`. When the CLI
  input moves, its `meshcore>=` requirement can outrun the local library
  (`pythonRuntimeDepsCheck` fails). Bump `meshcore` (version + hash) to match.
- Browser: Brave through the Chromium Home Manager module.

YAAC is packaged from its upstream zip with a small wrapper around Java. If it
fails during unpack, keep the derivation's `dontUnpack`/manual unzip behavior.
Upstream only serves the latest `YAAC.zip` from one URL, so the pinned hash goes
stale whenever it releases (it was already stale for the 2026-09-04 build and
was refreshed then). If the build fails with a hash mismatch, set `version` to
the new file date and update the hash; the bump recipe is in the comment in
`home/programs/packages.nix`.

Fish: the prompt is stock Tide (`fishPlugins.tide`), Classic style with angled
separators, dark segments, a two-line prompt and many icons (needs a Nerd Font;
kitty uses Iosevka Nerd Font). `interactiveShellInit` in `home/shell/fish.nix`
runs `tide configure --auto ...` once, then records `_mickium_tide_config` as a
universal variable. To change the look, edit the flags and bump that version
number so it re-applies; running `tide configure` by hand also works but is
overwritten on the next bump. Other fish plugins: `fzf.fish` (the only fuzzy
finder binding: skim was removed because both bound Ctrl+R), `sponge`,
`autopair`, `done` (desktop notification when a long command finishes) and
`puffer` (`!!` and `...` expansion). `programs.nix-your-shell` keeps fish
inside `nix develop`/`nix shell`. Fish has no `sudo` alias; `sudo` is the `doas`
wrapper from `modules/core.nix`.

## AI CLIs and Claude God Mode

`home/programs/ai.nix` installs `claude-code` (through
`programs.claude-code`) and `codex`, and declares everything the
claude-god-mode `install.sh` would set up
(https://github.com/Itachi-1824/claude-god-mode). Do not run that script; it
would fight the declared files.

- `~/.claude/agents`, `hooks/` (serena guards), `bin/` (hook scripts) and
  `CLAUDE.md` are symlinks into the `claude-god-mode` input. `CLAUDE.md` is
  the upstream template plus the `@RTK.md` and graphify lines that `rtk init`
  and `graphify install` would append; `RTK.md` and the graphify skill are
  generated at build time by those same commands.
- `~/.claude/agents` also holds `sol-worker` and `terra-worker` from
  `home/programs/claude-agents/`, merged with the god-mode agents through a
  `symlinkJoin` (the Home Manager module accepts `agents` or `agentsDir`, not
  both). Both are Haiku relays that run `codex-delegate <sol|terra> <brief>`,
  which runs `codex exec` read-only (bubblewrap sandbox) on `gpt-6.2-sol` or
  `gpt-6.1-terra`, billed to the ChatGPT login in `~/.codex`. Read-only only
  blocks writes, so the wrapper also runs Codex inside an outer `bwrap` that
  mounts empty tmpfs over credential folders (`~/.ssh`, gpg homedirs,
  keyrings, `~/.claude`, `~/.claude-mem`, `~/.config/gh`, `~/.config/21st-dev`,
  `~/.config/Claude`, Brave), and passes `--ignore-user-config --ignore-rules
  --ephemeral` so MCP servers that Codex Desktop adds to `~/.codex/config.toml`
  (`node_repl`, `cua_repl`) never load in a delegate run. Override the
  model with `CODEX_SOL_MODEL` / `CODEX_TERRA_MODEL`. A "Load sharing with
  ChatGPT" section added to `CLAUDE.md` tells the orchestrator when to use
  them; Claude keeps all edits. If Codex is logged out or out of usage, the
  agents report "failed" and Claude falls back to its own agents.
- `~/.claude/settings.json` stays a writable file (`mutableSettings = true`)
  so Claude Code and Claude Desktop can still save to it. Activation merges in
  the declared keys: the upstream `config/hooks.json` plus the `rtk hook
  claude` Bash hook, `enabledPlugins`, `env`, and `attribution`. Declared keys
  win on each switch; deleting one here does not remove it from the file.
- `env` sets `ENABLE_LSP_TOOL` plus `COZEMPIC_NO_AUTO_INIT`,
  `COZEMPIC_NO_GLOBAL_INIT` and `COZEMPIC_NO_AUTO_UPDATE`. The god-mode hooks
  already call cozempic; without these, cozempic copies its own hooks into
  every project's `.claude/settings.json` (so they run twice) and tries a
  `pip install --upgrade` each session.
- The hooks write per-project state (`.claude/HANDOVER.md`, `.onboarded`,
  `cache/`, `memories/`) and serena writes `.serena/`. This repo's
  `.gitignore` excludes them.
- Community plugins (claude-mem, caveman, ecc) come from directory
  marketplaces pinned in `flake.lock`. Official ones come from
  `claude-plugins-official`.
- claude-mem needs `bun` on PATH: its worker daemon uses `bun:sqlite` and
  will not start without it (log: "Bun runtime not found"). Its observer
  summarises sessions by running the `claude` CLI, so the CLI itself must be
  logged in (`claude auth status`). The Claude Desktop Code tab login does not
  count. Logs live in `~/.claude-mem/logs/`.
- MCP servers are merged into the `mcpServers` key of `~/.claude.json` by
  the `claudeMcpServers` activation step, not via Home Manager's MCP plugin, so
  tool names stay `mcp__serena__*` as the god-mode CLAUDE.md and guards
  expect. Servers removed here stay in the file until deleted by hand.
- Packaging: `rtk`, `context-mode`, `headroom`, `graphify`, `semgrep` come
  from nixpkgs. `cozempic` is built from PyPI in `ai.nix`; its wrapper exports
  `PYTHONPATH` because `cozempic guard --daemon` re-execs the bare interpreter
  (`python -m cozempic.cli`) and would otherwise fail with
  `No module named 'cozempic'`. `jcodemunch-mcp`,
  `mcp-compressor` and `serena` are `uvx` wrappers on `python313` that fetch
  from PyPI on first run (native wheels rely on nix-ld). The npx servers
  (docfork, shadcn, magicui, animotion, aceternity, dembrandt, glance) fetch on
  first run too. glance is pointed at nixpkgs' Playwright browsers. dembrandt
  runs as `npx -p dembrandt dembrandt-mcp`: `dembrandt-mcp` is a bin of the
  `dembrandt` package, not a package of its own. shadcn is the official
  `npx shadcn@latest mcp` server, not the god-mode default
  `mcp-remote https://www.shadcn.io/api/mcp`: that third-party endpoint
  answers 401 but its OAuth discovery and client registration return 404, so
  it can never sign in.
- 21st.dev Magic reads its key from `~/.config/21st-dev/api-key`; without
  the file that server exits with a message.
- The god-mode Bash "commit" hook is filtered out of the merged hooks in
  `ai.nix`. Despite its name it ran on every Bash call: it ran `git add -u`
  (staging unrelated work in whatever repo was current), formatted staged
  files, and ran `npx --yes biome`, an unrelated npm package (the formatter is
  `@biomejs/biome`). Its `--no-verify` check never fired because of broken
  quoting. After a switch, this should print `0`:
  `jq '[.hooks.PreToolUse[].hooks[].command|select(test("git add -u"))]|length' ~/.claude/settings.json`.

## Codex Desktop for Linux

`home/programs/codex-desktop.nix` enables `programs.codexDesktopLinux` from
the `codex-desktop-linux` flake input
(https://github.com/ilysenko/codex-desktop-linux), an unofficial Linux build
of OpenAI's Codex Desktop. The Home Manager module is imported at the top
level in `home/default.nix` (same pattern as `nix-index-db`), and the config
file sets `cliPackage = pkgs.codex;` so the Desktop launcher is wrapped with
an explicit `CODEX_CLI_PATH` pointing at the `codex` CLI already installed via
`home/programs/ai.nix`, instead of depending on session `PATH`.

Only the base package variant is enabled. `computerUseUi.enable`,
`remoteMobileControl.enable`, and `remoteControl.enable` are left off; they
pull in extra runtime deps (`ydotool`, AT-SPI, an app-server exposed over a
listener) and are opt-in on purpose. Turn them on in
`home/programs/codex-desktop.nix` if needed later.

This package builds a Rust binary and repackages an upstream `Codex.dmg`
(fixed-output derivation), so first build/switch after adding it will take a
while and needs network access. If the upstream DMG hash goes stale, wait for
the input's daily hash-refresh bot and re-run `nix flake update
codex-desktop-linux`.

## Wine Prefix Note

There is a `d + "/wine"` expression in the Home Manager shell config. The `d`
is just a local variable for `config.xdg.dataHome`, so the resulting prefix is
under the XDG data directory. It is not a leftover user name.

## Tailscale

Tailscale is a system service and is configured to accept routes/DNS. The
helper service tries to keep it logged in for user `mick`.

For a fresh machine, the usual manual command is still useful:

```sh
sudo tailscale up --accept-dns --accept-routes --operator=mick
```

Subnet-router and exit-node flags are machine-role specific and should not be
blindly baked into every host. Mick's home server is the subnet router, not
Altar by default.

## Fresh Install Notes

The laptop install used BTRFS with normal subvolumes. Hardware config for a new
install may leave the tree dirty until committed.

Dirty Git tree warnings during Nix evaluation are warnings. They matter for
reproducibility but do not automatically make the build invalid.

If root cannot evaluate the flake because of Git ownership, the repo-level
system safe-directory config should fix it after a successful rebuild. Before
that config exists on a fresh install, a manual workaround may be needed
(for example `git config --global --add safe.directory '*'` as root on the
live USB).

After installing, rename `/etc/nixos/configuration.nix` to
`configuration.nix.installer-stub` so a stray non-flake `nixos-rebuild`
cannot build it.

## Known Sharp Edges

- The split-monitor-workspaces Lua package must come from the matching
  Hyprland release branch (see "Hyprland Version and
  Plugin").
- Do not pin Hyprland to a different nixpkgs than the system. Hyprland links
  `libgbm` from its own nixpkgs while the GPU driver (`/run/opengl-driver`)
  comes from main nixpkgs. When they drift too far apart (e.g. libgbm 25.1 vs
  Mesa 26.2), Hyprland aborts at startup with `Couldn't open a GBM device` /
  `CBackend::create() failed` and Ly drops straight back to the login screen.
  The crash report is in `~/.local/cache/hyprland/hyprlandCrashReport*.txt`.
- `/etc/nixos/configuration.nix` was the bare installer stub (no users, no
  SSH, no hostname). Any `nixos-rebuild` without `--flake`, including the old
  channel-based `system.autoUpgrade`, built that stub. Activating it deleted
  `mick`, dropped SSH and Tailscale, and left the machine unloginable
  (generation 33 on Altar, 2026-10-21). On Altar the stub is now renamed to
  `configuration.nix.installer-stub` so such a rebuild fails instead. Do the
  same on any new install.
- Never let root run Nix commands with `HOME=/home/mick`. That leaves
  root-owned files in `~/.local/cache/nix`, and `nix flake update` as mick then
  fails with "repository path … is not owned by current user". Fix it with
  `doas chown -R mick:users ~/.local/cache/nix`. `doas` resets `HOME`, but
  `keepenv` used to pass mick's `XDG_CACHE_HOME` through, so a plain
  `doas nixos-rebuild` hit this (2026-12-05). The doas rule in
  `modules/security.nix` now strips the XDG base-dir variables.
- `nixos-rebuild switch` over SSH can cut its own connection by restarting
  sshd/Tailscale mid-activation. Over SSH use `boot` and reboot, or run the
  switch inside `tmux`. Locally, `switch` is the normal command.
- On these hosts `sudo` is a wrapper around `doas`, so `sudo -i` and other
  sudo-only flags fail. Use `doas` directly.
- Mick's login shell is fish, including for non-interactive SSH commands. Wrap
  bash syntax (`$(...)`, `VAR=...`, `${PIPESTATUS}`) in `bash -c '…'` or
  `ssh host bash -s <<'EOF'`.
- Home Manager owns many files in `~/.config`; deleting stale unmanaged files
  may be needed if activation says a file is in the way.
- OpenSSH uses port 2764, not 22.
- Maxwell can refer to both a NixOS host config and a live Arch-based system.
  Confirm which one is being discussed before changing assumptions.
- Systemd-boot entry limiting is separate from Nix garbage collection.
- Android udev rules package was removed upstream; newer systemd uaccess rules
  supersede it, so do not re-add the removed package blindly.
- If Bubblewrap-based apps fail with `Unexpected capabilities but not setuid`,
  check that the Hyprland session is using the no-ambient-caps wrapper and that
  child processes no longer inherit `CAP_SYS_NICE`.

## Useful Maintenance Commands

Format Nix files:

```sh
nix fmt
```

Evaluate every host (cheap; catches removed options):

```sh
for h in altar maxwell wortox; do
  nix eval --raw .#nixosConfigurations.$h.config.system.build.toplevel.drvPath
done
```

Build a host without installing it:

```sh
nix build .#nixosConfigurations.altar.config.system.build.toplevel
```

Update inputs and apply the result (locally):

```sh
cd ~/Mickium
nix flake update                                 # as mick, never as root
doas nixos-rebuild switch --flake ~/Mickium#altar
```

Update Altar remotely over Tailscale (same thing; `boot` survives a dropped
connection):

```sh
ssh Altar
cd ~/Mickium
git pull --rebase
doas nixos-rebuild boot --flake ~/Mickium#altar
```

Roll back: pick an older generation in the systemd-boot menu, or make the
previous one the default again:

```sh
doas nixos-rebuild boot --rollback
```

### Recovering an Unbootable or Unloginable Machine

From a NixOS live USB (Altar layout: BTRFS on `nvme0n1p2` with subvolumes
`@`, `@nix`, `@home`, `@log`, `@persist`; ESP on `nvme0n1p1`):

```sh
D=/dev/nvme0n1p2
mount -o subvol=@ $D /mnt
mount -o subvol=@nix $D /mnt/nix
mount -o subvol=@home $D /mnt/home
mount -o subvol=@log $D /mnt/var/log
mount -o subvol=@persist $D /mnt/persist
mount /dev/nvme0n1p1 /mnt/boot

# Point the system profile at a known-good generation and rewrite the bootloader
nixos-enter --root /mnt -c "nix-env -p /nix/var/nix/profiles/system --set /nix/var/nix/profiles/system-NN-link \
  && NIXOS_INSTALL_BOOTLOADER=1 /nix/var/nix/profiles/system/bin/switch-to-configuration boot"

# Or build and install the flake directly onto the disk
TMPDIR=/mnt/var/tmp/nixbuild nixos-install --root /mnt \
  --flake /mnt/home/mick/Mickium#altar --no-root-passwd --no-channel-copy
```

The live USB keeps its Nix store in RAM. Long builds can OOM-kill `nix`, so run
`nix-collect-garbage` on the live system (never with `--store /mnt`) between
attempts. Keep `TMPDIR` on the disk. Run `nix flake update` as the live
`nixos` user (uid 1000, the repo owner), not root.

If `git pull --rebase` reports local hardware/config changes, inspect them
first. Host hardware config changes are often legitimate machine-local updates.

Check Git state:

```sh
git status --short
git log --oneline -n 12
```

Check failed Home Manager service:

```sh
systemctl status home-manager-mick.service --no-pager -l
journalctl -u home-manager-mick.service -b --no-pager -l
```

Check SSH port:

```sh
sudo ss -tlnp | grep sshd
```

## Future-Agent Rules

- Check `git status --short` before editing. There may be user changes.
- Do not revert unrelated dirty files.
- Keep `DESCRIPTION.MD` present and current whenever functional config changes
  are made.
- If Mick asks to commit everything, include both assistant-made changes and
  existing user-made dirty changes after reviewing the diff.
- Prefer editing repo sources over generated Home Manager targets.
- For docs-only changes, commit only the docs file and avoid pulling in dirty
  config files.
- For workspace Lua API errors after a Hyprland update, check the package pin first.
- `CLAUDE.md` holds the short agent-facing rules. Keep it consistent with this
  file.
- For Doom failures, inspect the activation copy/sync behavior before changing
  Doom modules.
- For SSH issues, remember both client and server are intended to use port 2764.
