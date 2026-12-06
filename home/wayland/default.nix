{pkgs, ...}:
# Wayland config
{
  imports = [
    ./waybar.nix
    ./hyprland.nix
  ];

  home.packages = with pkgs; [
    # screenshot
    awww
    grim
    slurp

    libnotify
    libsixel
    bemenu
    brightnessctl
    wtype
    swaybg
    swayidle
    hypridle
    hyprlock
    gtklock
    equibop
    signal-desktop
    wl-screenrec
    wl-clipboard
    hyprpicker
    # hyprlock's uptime label needs `uptime -p`; coreutils' uptime rejects -p.
    (writeShellScriptBin "procps-uptime" ''exec ${procps}/bin/uptime "$@"'')
  ];

  services = {
    # Text history; images are stored by hypr-config/scripts/image-copy-notify.sh,
    # which also sends the "Image Copied" notification.
    cliphist = {
      enable = true;
      allowImages = false;
    };
    hyprpolkitagent.enable = true;
  };

  # make stuff work on wayland
  home.sessionVariables = {
    QT_QPA_PLATFORM = "wayland";
    SDL_VIDEODRIVER = "wayland";
    XDG_SESSION_TYPE = "wayland";
  };

  # fake a tray to let apps start
  # https://github.com/nix-community/home-manager/issues/2064
  systemd.user.targets.tray = {
    Unit = {
      Description = "Home Manager System Tray";
      Requires = ["graphical-session-pre.target"];
    };
  };
}
