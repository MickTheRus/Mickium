{
  pkgs,
  # default,
  ...
}: {
  home.packages = with pkgs; [
    gh
    lazygit
  ];

  programs = {
    delta = {
      enable = true;
      enableGitIntegration = true;
      # TODOTHIS
      # options.map-styles = "bold purple => syntax ${default.xcolors.mauve}, bold cyan => syntax ${default.xcolors.blue}";
    };

    git = {
      enable = true;
      package = pkgs.gitFull;

      settings = {
        diff.colorMoved = "default";
        merge.conflictstyle = "diff3";
        safe.directory = "/home/mick/Mickium";

        alias = {
          a = "add";
          b = "branch";
          c = "commit";
          ca = "commit --amend";
          cm = "commit -m";
          cho = "checkout";
          d = "diff";
          ds = "diff --staged";
          p = "push";
          pf = "push --force-with-lease";
          pl = "pull";
          l = "log";
          r = "rebase";
          s = "status --short";
          ss = "status";
          forgor = "commit --amend --no-edit";
          graph = "log --all --decorate --graph --oneline";
          logrep = "log --decorate --oneline --grep=";
          oops = "checkout --";
        };

        user = {
          email = "nikolai.romanchenko@proton.me";
          name = "MickTheRus";
        };
      };

      ignores = ["*~" "*.swp" "result" "result-*" ".direnv" "node_modules"];

      # signing = {
      #   key = "";
      #   signByDefault = true;
      # };
      # editor = "";
    };
  };
}
