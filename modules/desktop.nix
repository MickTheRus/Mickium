{
  config,
  pkgs,
  lib,
  ...
}: let
  wrapHyprlandNoAmbientCaps = package:
    (pkgs.symlinkJoin {
      name = "${package.name}-no-ambient-caps";
      paths = [package];
      nativeBuildInputs = [pkgs.makeBinaryWrapper];
      # security.wrappers requires an ELF target, so use a binary wrapper that
      # runs the real Hyprland through capsh with ambient capabilities cleared.
      postBuild = ''
        rm -rf "$out/share/systemd"
        # 0.57 adds lib/systemd/user -> ../../share/systemd/user, now dangling.
        rm -rf "$out/lib/systemd"

        rm "$out/bin/Hyprland"
        makeBinaryWrapper ${pkgs.libcap}/bin/capsh "$out/bin/Hyprland" \
          --add-flag --noamb \
          --add-flag -- \
          --add-flag -c \
          --add-flag 'exec "$0" "$@"' \
          --add-flag ${package}/bin/Hyprland
      '';
    })
    // {
      inherit (package) passthru providedSessions version;
      meta =
        (package.meta or {})
        // {
          outputsToInstall = ["out"];
        };
      override = _: wrapHyprlandNoAmbientCaps package;
    };
  hyprlandNoAmbientCaps = wrapHyprlandNoAmbientCaps pkgs.hyprland;
in {
  programs = {
    dconf.enable = true;
    steam.enable = true;
    # Claude Desktop downloads generic Linux Claude Code binaries at runtime.
    nix-ld.enable = true;
    hyprland.package = hyprlandNoAmbientCaps;
  };

  # Bubblewrap/pressure-vessel need user namespaces and reject inherited ambient
  # capabilities. Ly grants the session CAP_SYS_NICE, so Hyprland is wrapped
  # above to clear capabilities before it starts user apps. Unprivileged user
  # namespaces are enabled by default on non-hardened kernels.

  # TLP owns CPU/USB/PCIe power policy; auto-cpufreq and powertop would fight it.
  powerManagement.enable = true;

  services = {
    dbus = {
      packages = [pkgs.gcr_4];
      enable = true;
    };
    udev.packages = [];

    journald.settings.Journal = {
      SystemMaxUse = "50M";
      RuntimeMaxUse = "10M";
    };

    # To mount drives with udiskctl command
    udisks2.enable = true;
    printing.enable = true;

    fprintd = {
      enable = true;
      package = pkgs.fprintd;
    };

    # power management
    # thermald only supports Intel CPUs; on AMD it exits with "Unsupported cpu
    # model or platform".
    thermald.enable = config.hardware.cpu.intel.updateMicrocode;
    tlp = {
      enable = true;
      settings = {
        CPU_SCALING_GOVERNOR_ON_AC = "performance";
        CPU_SCALING_GOVERNOR_ON_BAT = "powersave";

        CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";
        CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";

        USB_AUTOSUSPEND = 1;
        CPU_BOOST_ON_AC = 1;
        CPU_BOOST_ON_BAT = 0;
        CPU_HWP_DYN_BOOST_ON_AC = 1;
        CPU_HWP_DYN_BOOST_ON_BAT = 0;

        CPU_MIN_PERF_ON_AC = 0;
        CPU_MAX_PERF_ON_AC = 100;
        CPU_MIN_PERF_ON_BAT = 0;
        CPU_MAX_PERF_ON_BAT = 30;
      };
    };

    # Lock before sleeping; hypridle handles loginctl lock-session before suspend.
    # Plain suspend by default: hosts without swap (and with `nohibernate`)
    # cannot hibernate, and logind refuses an action it cannot perform. Altar
    # overrides these to suspend-then-hibernate in hosts/default.nix.
    # HibernateDelaySec belongs in sleep.conf (modules/core.nix), not logind.
    logind = {
      settings.Login = {
        HandleLidSwitch = lib.mkDefault "suspend";
        HandleLidSwitchExternalPower = lib.mkDefault "suspend";
        HandleLidSwitchDocked = lib.mkDefault "suspend";
        HandlePowerKey = lib.mkDefault "suspend";
      };
    };

    atd.enable = true;
    fstrim.enable = true;

    # Monthly btrfs scrub, only on hosts that actually have a btrfs filesystem
    # (Maxwell does not, and the module asserts without one).
    btrfs.autoScrub.enable = lib.mkDefault (
      builtins.any (fs: fs.fsType == "btrfs") (lib.attrValues config.fileSystems)
    );

    # Drive health alerts as desktop notifications, and LVFS firmware updates
    # (`fwupdmgr get-updates`, `fwupdmgr update`).
    smartd = {
      enable = true;
      notifications.systembus-notify.enable = true;
    };
    fwupd.enable = true;
    upower.enable = true;

    # For android file transfer via usb, or better check on KDE connect
    gvfs.enable = true;

    # Location for the Waybar weather module. Wi-Fi positioning through
    # BeaconDB (default provider), falling back to IP geolocation. Modem and
    # network-GPS (NMEA over Avahi) sources are off: this laptop has neither,
    # and a network NMEA feed could spoof the location.
    geoclue2 = {
      enable = true;
      enable3G = false;
      enableCDMA = false;
      enableNmea = false;
      # The demo `where-am-i` tool, which the weather script calls.
      appConfig."geoclue-where-am-i" = {
        isAllowed = true;
        isSystem = false;
      };
    };

    tailscale = {
      enable = true;
      openFirewall = true;
      useRoutingFeatures = "client";
      extraUpFlags = [
        "--accept-dns"
        "--accept-routes"
      ];
    };

    # Pipewire setup, just these lines enough to make sane default for it
    pipewire = {
      enable = true;
      alsa = {
        enable = true;
        support32Bit = true;
      };
      wireplumber.enable = true;
      pulse.enable = true;
      # jack.enable is deprecated (sets a global LD_LIBRARY_PATH) and nothing
      # here uses JACK. If an app needs it, add pkgs.pipewire.jack and run it
      # with `pw-jack <app>`.
    };
    pulseaudio.enable = lib.mkForce false;
  };

  services.displayManager = {
    ly.enable = true;
    # The session wrapper otherwise re-execs itself through systemd-cat, which
    # sends Ly's "shell" session's tty output to the journal: blank screen,
    # blinking cursor. Session output goes to Ly's session log instead.
    logToJournal = false;
  };

  programs.hyprland.enable = true;

  systemd.services = {
    tailscaled-login = {
      description = "Start Tailscale login flow when unauthenticated";
      after = [
        "network-online.target"
        "tailscaled.service"
      ];
      wants = [
        "network-online.target"
        "tailscaled.service"
      ];
      wantedBy = ["multi-user.target"];
      path = [
        config.services.tailscale.package
        pkgs.jq
      ];
      serviceConfig = {
        Type = "simple";
        Restart = "on-failure";
        RestartSec = "30s";
      };
      script = ''
        state="$(tailscale status --json --peers=false | jq -r '.BackendState // empty' 2>/dev/null || true)"

        if [ "$state" = "Running" ]; then
          echo "Tailscale is already running"
          exit 0
        fi

        echo "Starting Tailscale. Complete the sign-in URL shown below if this device is not authenticated yet."
        exec tailscale up --accept-dns --accept-routes --operator=mick --timeout=0s
      '';
    };

    seatd = {
      enable = true;
      description = "Seat management daemon";
      script = "${pkgs.seatd}/bin/seatd -g wheel";
      serviceConfig = {
        Type = "simple";
        Restart = "always";
        RestartSec = "1";
      };
      wantedBy = ["multi-user.target"];
    };
  };

  hardware = {
    graphics = {
      enable = true;
      enable32Bit = true;
    };
  };

  fonts = {
    packages = with pkgs; [
      noto-fonts
      unifont
      # symbola # this font is unfree
      noto-fonts-color-emoji
      julia-mono

      nerd-fonts.iosevka
      nerd-fonts.symbols-only
    ];

    enableDefaultPackages = true;

    # this fixes emoji stuff
    fontconfig = {
      defaultFonts = {
        monospace = [
          "Iosevka Nerd Font Mono"
          "Noto Color Emoji"
        ];
        sansSerif = ["Iosevka Nerd Font" "Noto Sans" "Noto Serif"];
        serif = ["Iosevka Nerd Font" "Noto Serif" "Noto Sans"];
        emoji = ["Noto Color Emoji" "Symbola" "Noto Sans"];
      };
    };
  };
  xdg.portal = {
    enable = true;
    extraPortals = [pkgs.xdg-desktop-portal-gtk];
  };
}
