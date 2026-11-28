{
  config,
  lib,
  inputs,
  ...
}: {
  environment = {
    # set channels (backwards compatibility)
    etc = {
      "gitconfig".text = ''
        [safe]
          directory = /home/mick/Mickium
      '';
      "nix/flake-channels/nixpkgs".source = inputs.nixpkgs;
      "nix/flake-channels/home-manager".source = inputs.home-manager;
    };
  };

  nixpkgs = {
    config = {
      permittedInsecurePackages = [
        "ventoy-1.1.18"
        # 2026-11-28: CVE-2026-111497/114938, nixpkgs#590447. Drop once fixed.
        "rider-2026.2.4"
      ];
      allowUnfree = true;
      allowBroken = false;
    };
    overlays = [
      (_final: prev: {
        hyprlandPlugins =
          prev.hyprlandPlugins
          // {
            # Not in nixpkgs. Pinned to the plugin commit hyprpm.toml lists for
            # Hyprland 0.56.2; bump it alongside Hyprland.
            split-monitor-workspaces = prev.hyprlandPlugins.mkHyprlandPlugin {
              pluginName = "split-monitor-workspaces";
              version = "1.2.0-unstable-2026-10-31";
              src = prev.fetchFromGitHub {
                owner = "zjeffer";
                repo = "split-monitor-workspaces";
                rev = "23f9b1125c0a8c17d473bd4e3dab128f9b9d90a4";
                hash = "sha256-lup85KjDGFXFbaUGaFp2JxhhMKr32iE/pXOqIkht6Cw=";
              };
              nativeBuildInputs = [prev.meson prev.ninja];
              buildInputs = [prev.lua5_5];
              meta = {
                description = "Split Hyprland workspaces between monitors";
                homepage = "https://github.com/zjeffer/split-monitor-workspaces";
              };
            };
          };
      })
    ];
  };

  # TODOTHIS: Got some error on docbook,
  # see-> https://github.com/NixOS/nixpkgs/blob/nixos-unstable/nixos/modules/misc/documentation.nix

  # faster rebuilding
  documentation = {
    enable = true;
    nixos.enable = true;
    doc.enable = false;
    info.enable = true;
    man = {
      enable = true;
      cache.enable = true; # will take little time
    };
    dev.enable = false;
  };

  # Collect garbage and delete generation every 6 day. Will help to get some storage space.
  # Better to atleast keep it for few days, as you do major update (unstable), if something breaks you can roll back.
  nix = {
    optimise.automatic = true;
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };

    # Make builds run with low priority so my system stays responsive
    daemonCPUSchedPolicy = "idle";
    daemonIOSchedClass = "idle";

    # pin the registry to avoid downloading and evaling a new nixpkgs version every time
    registry = lib.mapAttrs (_: value: {flake = value;}) inputs;

    # This will additionally add your inputs to the system's legacy channels
    # Making legacy nix commands consistent as well, awesome!
    nixPath = lib.mapAttrsToList (key: value: "${key}=${value.to.path}") config.nix.registry;

    settings = {
      flake-registry = "/etc/nix/registry.json";
      auto-optimise-store = true;
      builders-use-substitutes = true;
      # allow sudo users to mark the following values as trusted
      allowed-users = ["@wheel"];
      # only allow sudo users to manage the nix store
      trusted-users = ["@wheel" "root"];
      warn-dirty = false;
      sandbox = true;
      max-jobs = "auto";
      # continue building derivations if one fails
      keep-going = true;
      log-lines = 20;
      experimental-features = ["flakes" "nix-command"];

      # use binary cache, its not gentoo
      # substituters = [
      #   "https://nix-community.cachix.org"
      # ];
      #
      # trusted-public-keys = [
      #   "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      # ];
    };
  };
  # Rebuild from the local checkout, honouring the committed flake.lock (run
  # `nix flake update` yourself). Running as root, letting it update inputs
  # would leave root-owned files in the repo. "boot" applies on next reboot
  # instead of switching a live session.
  system.autoUpgrade = {
    enable = true;
    flake = "/home/mick/Mickium#${lib.toLower config.networking.hostName}";
    upgrade = false;
    operation = "boot";
  };
}
