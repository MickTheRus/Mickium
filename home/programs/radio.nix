{
  config,
  lib,
  pkgs,
  ...
}: let
  # The RT Systems programmers are installed by hand into this Wine prefix; see
  # "Radio programmers" in DESCRIPTION.MD for how it was built.
  prefix = "${config.xdg.dataHome}/wine-radio/rtsystems";
  wine = pkgs.wineWow64Packages.stableFull;

  # module: RadioEngine_V5.exe /m: name, dir: folder under C:\RT Systems V5,
  # ext: RT data file extension, mime: custom MIME type for that extension,
  # com/usbId (optional): Wine COM port and /dev/serial/by-id glob used to find
  # the cable, so the launcher can wait for the radio and map the port to it.
  radios = [
    {
      id = "rt-thd75";
      title = "RT Systems TH-D75";
      dir = "Kenwood\\THD75_V5";
      module = "THD75RadioData";
      com = "Com3";
      usbId = "usb-JVCKENWOOD_TH-D75-*";
      exts = ["THD75" "d75"];
      mime = "application/x-rtsystems-thd75";
    }
    {
      id = "rt-dmr6x2pro";
      title = "RT Systems DMR-6X2 Pro";
      dir = "BTech\\DMR6X2_V5";
      module = "DMR6X2ProRadioData";
      exts = ["DMR6X2Pro"];
      mime = "application/x-rtsystems-dmr6x2pro";
    }
    {
      id = "rt-atd578";
      title = "RT Systems AT-D578UV";
      dir = "AnyTone\\ATD578_V5";
      module = "ATD578RadioData";
      exts = ["ATD578"];
      mime = "application/x-rtsystems-atd578";
    }
  ];

  # Opens the programmer, converting an optional file argument to a Windows path.
  launcher = radio:
    pkgs.writeShellApplication {
      name = radio.id;
      runtimeInputs = [wine pkgs.libnotify];
      text = ''
        export WINEPREFIX="${prefix}"
        export WINEDEBUG=-all
        ${lib.optionalString (radio ? usbId) ''
          # Opening a saved file is offline editing, so only wait for the radio
          # when starting blank. RT_NO_RADIO=1 skips the wait too.
          if [ $# -eq 0 ] && [ -z "''${RT_NO_RADIO:-}" ]; then
            dev=""
            notified=""
            for _ in $(seq 60); do
              for f in /dev/serial/by-id/${radio.usbId}; do
                [ -e "$f" ] && dev="$(readlink -f "$f")"
              done
              [ -n "$dev" ] && break
              if [ -z "$notified" ]; then
                notify-send -a "${radio.title}" "Radio not detected" "Plug in the USB cable, power it on and set USB Function to COM."
                notified=1
              fi
              sleep 1
            done
            if [ -z "$dev" ]; then
              echo "${radio.title}: no radio detected" >&2
              exit 1
            fi
            wine reg add 'HKLM\Software\Wine\Ports' /v ${radio.com} /d "$dev" /f >/dev/null
          fi
        ''}
        cd "$WINEPREFIX/drive_c/RT Systems V5/${builtins.replaceStrings ["\\"] ["/"] radio.dir}"
        if [ $# -gt 0 ]; then
          exec wine RadioEngine_V5.exe "/m:${radio.module}" "$(winepath -w "$1")"
        fi
        exec wine RadioEngine_V5.exe "/m:${radio.module}"
      '';
    };

  mimeXml = pkgs.writeText "rt-systems.xml" ''
    <?xml version="1.0" encoding="UTF-8"?>
    <mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
    ${builtins.concatStringsSep "\n" (map (r: ''
        <mime-type type="${r.mime}">
          <comment>${r.title} data file</comment>
      ${builtins.concatStringsSep "\n" (map (e: "    <glob pattern=\"*.${e}\" case-sensitive=\"false\"/>") r.exts)}
        </mime-type>'')
    radios)}
    </mime-info>
  '';
in {
  home.packages = map launcher radios;

  xdg = {
    dataFile."mime/packages/rt-systems.xml".source = mimeXml;

    desktopEntries = builtins.listToAttrs (map (r: {
        name = r.id;
        value = {
          name = r.title;
          comment = "Radio programming software (Wine)";
          exec = "${r.id} %f";
          icon = "applications-electronics";
          categories = ["HamRadio" "Utility"];
          mimeType = [r.mime];
        };
      })
      radios);

    mimeApps.defaultApplications = builtins.listToAttrs (map (r: {
        name = r.mime;
        value = ["${r.id}.desktop"];
      })
      radios);
  };
}
