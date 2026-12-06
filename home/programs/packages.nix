{
  inputs,
  pkgs,
  ...
}: let
  py = pkgs.python3Packages;

  yaac = pkgs.stdenvNoCC.mkDerivation {
    pname = "yaac";
    version = "2026-11-15";

    # Upstream only ever serves the latest YAAC.zip from this URL, so the hash
    # goes stale whenever it releases. To bump: set `version` to the file's
    # modified date (see sourceforge.net/projects/yetanotheraprsc/best_release.json)
    # and take the new hash from `nix-prefetch-url` + `nix hash convert`.
    src = pkgs.fetchurl {
      url = "https://downloads.sourceforge.net/project/yetanotheraprsc/YAAC.zip";
      hash = "sha256-vIlcC+oD/SEj/8nUUCNmNqhwXlTB+j+PQsgf1c3epv0=";
    };

    dontUnpack = true;

    nativeBuildInputs = with pkgs; [
      makeWrapper
      unzip
    ];

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/share/yaac" "$out/bin"
      unzip -q "$src" -d "$out/share/yaac"
      yaac_jar="$(find "$out/share/yaac" -name YAAC.jar -print -quit)"

      makeWrapper ${pkgs.jre}/bin/java "$out/bin/yaac" \
        --run "cd $(dirname "$yaac_jar")" \
        --add-flags "-jar $yaac_jar"

      runHook postInstall
    '';
  };

  meshcore = py.buildPythonPackage rec {
    pname = "meshcore";
    version = "2.3.17";
    pyproject = true;

    src = py.fetchPypi {
      inherit pname version;
      hash = "sha256-1IqyXgMya46XbNEd1r/PtKEAl/oUV7k+773VPLVQnA8=";
    };

    build-system = [py.hatchling];

    dependencies = with py; [
      bleak
      pycayennelpp
      pyserial-asyncio-fast
      pycryptodome
    ];

    pythonImportsCheck = ["meshcore"];
  };

  meshcore-cli = py.buildPythonPackage {
    pname = "meshcore-cli";
    version = "1.6.10";
    pyproject = true;

    src = inputs.meshcore-cli;

    build-system = with py; [
      hatchling
      setuptools
      wheel
    ];

    dependencies = with py; [
      meshcore
      bleak
      click
      prompt-toolkit
      pyserial
      requests
      pycryptodome
    ];

    doCheck = false;
  };
in {
  # Hyprland is not auto-detected as a GNOME session by Electron.
  home.sessionVariables.CLAUDE_PASSWORD_STORE = "gnome-libsecret";

  home.packages = with pkgs; [
    # misc
    # ax25-tools # FTBFS in nixpkgs 2026-10-20: linux/hdlcdrv.h gone from kernel headers; re-enable when fixed
    blender
    bolt-launcher
    direwolf
    inputs.claude-desktop.packages.${pkgs.stdenv.hostPlatform.system}.claude-desktop
    claude-code
    codex
    chirp
    cutecom
    gpsbabel
    inkscape
    jetbrains.rider
    kdePackages.kdeconnect-kde
    kicad
    kitty
    krita
    meshcore-cli
    meshtastic
    prismlauncher
    qbittorrent
    scrcpy
    seahorse
    thunar
    thunar-volman
    ventoy
    yazi
    yaac
    libnotify
    xdg-utils
  ];
}
