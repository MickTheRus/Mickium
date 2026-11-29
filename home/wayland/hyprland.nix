{
  lib,
  pkgs,
  osConfig,
  ...
}: let
  hostName = osConfig.networking.hostName or "";
  monitorConfig =
    if hostName == "Altar"
    then ./hypr-config/monitors/Altar.lua
    else if hostName == "Maxwell"
    then ./hypr-config/monitors/Maxwell.lua
    else ./hypr-config/monitors/default.lua;
  workspaceSource = pkgs.fetchFromGitHub {
    owner = "zjeffer";
    repo = "split-monitor-workspaces";
    rev = "5fd2f066d12e727365535bb13beec78f8dbe4157";
    hash = "sha256-fy4pK/cuzazLOGdHR/597Yvik+2xbO/O6hehWtbd65k=";
  };
in {
  xdg.configFile = {
    "hypr/Wallpaper.jpeg".source = ./hypr-config/Wallpaper.jpeg;
    "hypr/colors.conf".source = ./hypr-config/colors.conf;
    "hypr/hypridle.conf".source = ./hypr-config/hypridle.conf;
    "hypr/hyprlock.conf".source = ./hypr-config/hyprlock.conf;
    "hypr/scripts".source = ./hypr-config/scripts;
    "pypr/config.toml".source = ./hypr-config/pyprland.toml;
  };

  home.packages = with pkgs; [
    ninja
    cmake
    cpio
    jaq
    hyprshot
    hyprmon
    hyprmoncfg
    pyprland
    swaybg
    hyprwayland-scanner
    (writeShellScriptBin "vesktop" ''
      exec ${lib.getExe pkgs.equibop} "$@"
    '')
  ];
  wayland.windowManager.hyprland = {
    enable = true;
    configType = "lua";
    extraLuaFiles = {
      "mickium.autostart" = {
        content = ./hypr-config/conf/autostart.lua;
        autoLoad = false;
      };
      "mickium.env" = ./hypr-config/conf/env.lua;
      "mickium.monitors" = monitorConfig;
      "mickium.rules" = ./hypr-config/conf/rules.lua;
      "mickium.keybinds" = {
        content = ./hypr-config/conf/keybinds.lua;
        autoLoad = false;
      };
    };
    xwayland.enable = true;
    systemd.enable = true;
    extraConfig =
      ''
        package.path = package.path .. ";${workspaceSource}/lua/?.lua"
      ''
      + builtins.readFile ./hypr-config/hyprland.lua;
  };
}
