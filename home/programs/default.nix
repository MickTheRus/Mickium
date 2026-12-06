{
  config,
  pkgs,
  ...
}: {
  imports = [
    ./xdg.nix
    ./qt.nix
    ./browser.nix
    ./gtk.nix
    ./aria2.nix
    ./swaync.nix
    ./games.nix
    ./packages.nix
    ./media.nix
    ./rofi.nix
    ./codex-desktop.nix
    ./ai.nix
    ./radio.nix
  ];

  programs = {
    man = {
      enable = true;
      generateCaches = true; # will take little time
    };

    gpg = {
      enable = true;
      homedir = "${config.xdg.dataHome}/gnupg";
    };
  };

  # HM's set-SSH_AUTH_SOCK runs gpgconf without GNUPGHOME, so with a custom
  # homedir it exports a socket path that does not exist.
  systemd.user.services.set-SSH_AUTH_SOCK.Service.Environment = [
    "GNUPGHOME=${config.programs.gpg.homedir}"
  ];

  services = {
    gpg-agent = {
      enable = true;
      enableSshSupport = true;
      enableFishIntegration = true;
      enableZshIntegration = false;
      pinentry.package = pkgs.pinentry-qt;
    };
  };
}
