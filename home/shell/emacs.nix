{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  doomSourceVersion =
    inputs.doom-emacs.rev
    or inputs.doom-emacs.lastModifiedDate
    or "unknown";

  doomDir = "${config.xdg.configHome}/emacs";
  # Written only after a successful sync, and tied to the Doom source version
  # so a Doom bump triggers a fresh sync before the daemon starts.
  doomSyncedMarker = "${doomDir}/.local/mickium-doom-synced-${doomSourceVersion}";

  doomSyncPath = [
    config.programs.emacs.finalPackage
    pkgs.coreutils
    pkgs.fd
    pkgs.findutils
    pkgs.git
    pkgs.gnutar
    pkgs.gzip
    pkgs.ripgrep
  ];

  doomSyncScript = pkgs.writeShellScript "doom-sync" ''
    set -eu
    doom_dir="${doomDir}"
    [ -x "$doom_dir/bin/doom" ] || { echo "doom-sync: $doom_dir/bin/doom missing" >&2; exit 1; }
    [ -e "${doomSyncedMarker}" ] && exit 0

    # A fetch that failed offline leaves an empty clone (no commits), and Doom
    # skips cloning into a folder that already exists. Move such clones aside.
    for repo in "$doom_dir"/.local/straight/repos/*/; do
      [ -d "$repo.git" ] || continue
      if ! git -C "$repo" rev-parse -q --verify HEAD >/dev/null; then
        echo "doom-sync: moving aside empty clone $repo" >&2
        mv "''${repo%/}" "''${repo%/}.broken-$(date +%s)"
      fi
    done

    "$doom_dir/bin/doom" profile sync --all
    "$doom_dir/bin/doom" sync
    find "$doom_dir/.local" -maxdepth 1 -name 'mickium-doom-synced-*' -delete
    touch "${doomSyncedMarker}"
  '';
in {
  programs.emacs = {
    enable = true;
    package = pkgs.emacs-pgtk;
    extraPackages = epkgs:
      with epkgs; [
        treesit-grammars.with-all-grammars
        vterm
      ];
  };

  services.emacs = {
    enable = true;
    package = config.programs.emacs.finalPackage;
    client.enable = true;
    defaultEditor = true;
    startWithUserSession = "graphical";
  };

  # Doom sync runs as a user service after the network is up, not inside Home
  # Manager activation: activation runs at boot before Wi-Fi, and
  # home-manager-mick blocks logins for up to 30 minutes. The emacs daemon only
  # starts after a successful sync, so it no longer crash-loops on an
  # uninitialised Doom.
  systemd.user.services = {
    emacs = {
      Unit = {
        Wants = ["doom-sync.service"];
        After = ["doom-sync.service"];
        ConditionPathExists = doomSyncedMarker;
      };
      Service.Environment = ["DOOMDIR=${config.xdg.configHome}/doom"];
    };

    doom-sync = {
      Unit.Description = "Doom Emacs sync";
      Service = {
        Type = "oneshot";
        TimeoutStartSec = "30min";
        Environment = [
          "DOOMDIR=${config.xdg.configHome}/doom"
          "PATH=${lib.makeBinPath doomSyncPath}"
        ];
        # "-" prefix: offline, the sync still runs and fails without a marker.
        ExecStartPre = "-${pkgs.networkmanager}/bin/nm-online -q -t 120";
        ExecStart = "${doomSyncScript}";
      };
    };
  };

  home = {
    sessionVariables = {
      DOOMDIR = "${config.xdg.configHome}/doom";
    };

    activation = {
      # Replaces the Doom source when the pinned input changes but keeps .local/
      # (straight repos, history, workspaces), so a Doom bump does not force a
      # full package download. The versioned synced marker makes doom-sync run
      # again before the next emacs start.
      installDoomEmacs = lib.hm.dag.entryAfter ["linkGeneration"] ''
        doom_dir="${doomDir}"
        source_version="${doomSourceVersion}"
        marker="$doom_dir/.mickium-doom-source"

        if [ -L "$doom_dir" ] || [ ! -e "$marker" ] || [ "$(cat "$marker" 2>/dev/null || true)" != "$source_version" ]; then
          rm -rf "$doom_dir.tmp"
          mkdir -p "$(dirname "$doom_dir")"
          cp -R "${inputs.doom-emacs}" "$doom_dir.tmp"
          chmod -R u+rwX "$doom_dir.tmp"
          if [ -d "$doom_dir.tmp/sources/doom+/modules" ]; then
            cp -R "$doom_dir.tmp/sources/doom+/modules/." "$doom_dir.tmp/modules/"
          fi
          printf '%s\n' "$source_version" > "$doom_dir.tmp/.mickium-doom-source"
          if [ ! -L "$doom_dir" ] && [ -d "$doom_dir/.local" ]; then
            rm -rf "$doom_dir.tmp/.local"
            mv "$doom_dir/.local" "$doom_dir.tmp/.local"
          fi
          rm -rf "$doom_dir"
          mv "$doom_dir.tmp" "$doom_dir"
        fi
      '';
    };

    packages = with pkgs; [
      csharpier
      dockfmt
      fd
      multimarkdown
      nerd-fonts.symbols-only
      nixfmt
      ripgrep
      shellcheck
      shfmt
      (writeShellApplication {
        name = "doom";
        runtimeInputs = [
          config.programs.emacs.finalPackage
          fd
          git
          less
          ripgrep
        ];
        text = ''
          exec "${config.xdg.configHome}/emacs/bin/doom" "$@"
        '';
      })
    ];
  };
  # Doom itself is copied from the pinned flake input during activation because
  # Doom writes mutable state under ~/.config/emacs/.local.
  xdg.configFile = {
    "doom".source = ./doom;
  };
}
