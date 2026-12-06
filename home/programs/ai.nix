{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
# AI coding CLIs (Claude Code, Codex) plus the claude-god-mode toolkit
# (https://github.com/Itachi-1824/claude-god-mode), declared instead of
# running its install.sh. Covers what that script sets up: agents, CLAUDE.md,
# hooks + their helper scripts, official/community plugins, MCP servers, the
# token-pipeline tools, and ENABLE_LSP_TOOL.
let
  god = inputs.claude-god-mode;
  claudeDir = "${config.home.homeDirectory}/.claude";

  # uv-run tools that are not in nixpkgs. uvx caches them under
  # ~/.cache/uv and fetches from PyPI on first use; Nix's Python is used so uv
  # never downloads its own interpreter. Native wheels rely on nix-ld
  # (modules/desktop.nix).
  py = pkgs.python313;
  uvTool = name: args:
    pkgs.writeShellScriptBin name ''
      export UV_PYTHON_DOWNLOADS=never
      exec ${pkgs.uv}/bin/uvx --python ${py}/bin/python3 ${args} "$@"
    '';
  jcodemunch = uvTool "jcodemunch-mcp" "jcodemunch-mcp";
  mcp-compressor = uvTool "mcp-compressor" "mcp-compressor";
  serena = uvTool "serena" "--prerelease=allow --from serena-agent@latest serena";

  # Not in nixpkgs; pure Python with no runtime deps.
  cozempic = pkgs.python3Packages.buildPythonApplication rec {
    pname = "cozempic";
    version = "1.8.39";
    pyproject = true;
    src = pkgs.python3Packages.fetchPypi {
      inherit pname version;
      hash = "sha256-TGpzJ503F/kq7h3scIjsq1eT2djtXkR7tx8t78VVkZk=";
    };
    build-system = [pkgs.python3Packages.setuptools];
    pythonImportsCheck = ["cozempic"];
    # `cozempic guard --daemon` re-execs itself as `sys.executable -m
    # cozempic.cli`, which is the bare interpreter. Export the package path so
    # that child can still import cozempic.
    makeWrapperArgs = [
      "--prefix"
      "PYTHONPATH"
      ":"
      "${placeholder "out"}/${pkgs.python3Packages.python.sitePackages}"
    ];
    meta.mainProgram = "cozempic";
  };

  # What `rtk init -g` and `graphify install` would write into ~/.claude,
  # generated at build time from the same package versions.
  rtkInit = pkgs.runCommand "rtk-claude-init" {nativeBuildInputs = [pkgs.rtk];} ''
    export HOME=$TMPDIR
    rtk init -g --auto-patch </dev/null >/dev/null
    install -Dm444 $HOME/.claude/RTK.md $out/RTK.md
  '';
  graphifySkill = pkgs.runCommand "graphify-claude-skill" {nativeBuildInputs = [pkgs.graphify];} ''
    export HOME=$TMPDIR XDG_CACHE_HOME=$TMPDIR/cache
    graphify install </dev/null >/dev/null
    cp -r $HOME/.claude/skills/graphify $out
  '';

  # 21st.dev Magic needs an API key; keep it out of the store.
  magic21 = pkgs.writeShellScript "21st-dev-magic" ''
    key="''${XDG_CONFIG_HOME:-$HOME/.config}/21st-dev/api-key"
    if [ ! -r "$key" ]; then
      echo "21st-dev-magic: put your 21st.dev API key in $key" >&2
      exit 1
    fi
    API_KEY=$(cat "$key") exec ${pkgs.nodejs}/bin/npx -y @21st-dev/magic@latest
  '';

  # Runs a brief through an OpenAI model via the Codex CLI (ChatGPT login), so
  # Claude subagents can push work onto ChatGPT usage. Always read-only: the
  # sol-worker / terra-worker agents relay answers, Claude applies any edits.
  codexModels = {
    sol = "gpt-6.2-sol";
    terra = "gpt-6.1-terra";
  };
  codexDelegate = pkgs.writeShellScriptBin "codex-delegate" ''
    set -euo pipefail
    # Codex's Linux read-only sandbox uses bubblewrap from PATH.
    export PATH="${pkgs.bubblewrap}/bin:$PATH"
    usage() { echo "usage: codex-delegate <sol|terra> <brief-file|->" >&2; exit 2; }
    [ $# -eq 2 ] || usage
    case "$1" in
      sol) model="''${CODEX_SOL_MODEL:-${codexModels.sol}}" ;;
      terra) model="''${CODEX_TERRA_MODEL:-${codexModels.terra}}" ;;
      *) usage ;;
    esac
    if [ "$2" = - ]; then brief=$(cat); else brief=$(cat -- "$2"); fi
    [ -n "$brief" ] || { echo "codex-delegate: empty brief" >&2; exit 2; }
    out=$(mktemp -t codex-delegate.XXXXXX)
    log=$(mktemp -t codex-delegate-log.XXXXXX)
    trap 'rm -f "$out" "$log"' EXIT
    # -s read-only only blocks writes; Codex can still read any file and send
    # it to OpenAI. Hide credential folders behind empty tmpfs mounts, and skip
    # ~/.codex/config.toml so Desktop-added MCP servers (node_repl, cua_repl)
    # never load here.
    mask=()
    for d in .ssh .gnupg .local/share/gnupg .local/share/keyrings .claude \
             .claude-mem .config/gh .config/21st-dev .config/Claude \
             .config/BraveSoftware; do
      [ -e "$HOME/$d" ] && mask+=(--tmpfs "$HOME/$d")
    done
    if ! printf '%s\n' "$brief" | ${pkgs.coreutils}/bin/timeout 900 \
        ${pkgs.bubblewrap}/bin/bwrap --dev-bind / / "''${mask[@]}" -- \
        ${pkgs.codex}/bin/codex exec --ignore-user-config --ignore-rules \
          --ephemeral -m "$model" -s read-only \
          --skip-git-repo-check -C "$PWD" -o "$out" - >"$log" 2>&1; then
      echo "codex-delegate: $model failed:" >&2
      tail -n 20 "$log" >&2
      exit 1
    fi
    [ -s "$out" ] || { echo "codex-delegate: $model returned no answer" >&2; tail -n 20 "$log" >&2; exit 1; }
    echo "[model: $model]"
    cat "$out"
    echo
  '';

  # god-mode's 15 agents plus the two Codex relays. The Home Manager module
  # takes either agents or agentsDir, not both, so merge into one directory.
  agentsDir = pkgs.symlinkJoin {
    name = "claude-agents";
    paths = ["${god}/agents" ./claude-agents];
  };

  codexRouting = ''

    ## Load sharing with ChatGPT (sol-worker, terra-worker)
    Two extra agents relay a brief to OpenAI models through the Codex CLI, billed
    to Mick's ChatGPT plan instead of Claude usage. Both are read-only: they
    analyse and answer, they never edit files.
    - terra-worker (GPT-6.1-Terra): exploration, "where is X / how does Y work",
      summarising files or logs, docs lookups, first-pass triage. Prefer it over
      the researcher agent or Explore for questions about local code.
    - sol-worker (GPT-6.2-Sol): heavier read-only reasoning: second-opinion code
      review, debugging analysis, architecture and planning questions.
    Rules:
    - Give each a complete, self-contained brief (paths, what to look for, what
      to return). They cannot see this conversation.
    - Claude keeps all edits, final verification, and anything touching secrets
      or private data. Never send credentials, keys, or .env contents to them.
    - Their output is another model's opinion: check claims against the code
      before acting on them.
    - If one reports "failed" (usage limit, not logged in), fall back to the
      matching Claude agent instead of retrying.
    - Dispatch them in parallel with Claude agents when the work splits cleanly.
  '';

  npx = "${pkgs.nodejs}/bin/npx";
  stdio = command: args: {
    type = "stdio";
    inherit command args;
    env = {};
  };

  # Written into ~/.claude.json (not Home Manager's MCP plugin) so the tool
  # names stay mcp__serena__* etc., which the god-mode CLAUDE.md and the serena
  # guard hooks refer to.
  mcpServers = {
    context-mode = stdio "${pkgs.context-mode}/bin/context-mode" [];
    jcodemunch = stdio "${jcodemunch}/bin/jcodemunch-mcp" [];
    headroom = stdio "${pkgs.headroom}/bin/headroom" ["mcp" "serve"];
    serena = stdio "${serena}/bin/serena" [
      "start-mcp-server"
      "--context"
      "claude-code"
      "--project-from-cwd"
      "--open-web-dashboard"
      "False"
      "--enable-web-dashboard"
      "False"
    ];
    docfork = stdio npx ["-y" "docfork@latest"];

    # UI / design servers
    "21st-dev-magic" = stdio "${magic21}" [];
    # Official shadcn/ui server, local and keyless. The god-mode default
    # (mcp-remote to www.shadcn.io/api/mcp) is a third-party endpoint whose
    # OAuth discovery and client registration return 404, so it never connects.
    shadcn = stdio npx ["-y" "shadcn@latest" "mcp"];
    magicui = stdio npx ["-y" "magicui-mcp"];
    animotion = stdio npx ["-y" "animotion-mcp"];
    aceternity = stdio npx ["-y" "aceternityui-mcp@latest"];
    # dembrandt-mcp is a bin of the dembrandt package, not its own npm package.
    dembrandt = stdio npx ["-y" "-p" "dembrandt" "dembrandt-mcp"];
    glance =
      stdio npx ["-y" "glance-mcp"]
      // {
        env = {
          BROWSER_HEADLESS = "true";
          BROWSER_LAZY = "true";
          # Playwright can't run its own downloaded browsers on NixOS.
          PLAYWRIGHT_BROWSERS_PATH = "${pkgs.playwright-driver.browsers}";
          PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1";
        };
      };
  };
  mcpFile = pkgs.writeText "claude-mcp-servers.json" (builtins.toJSON mcpServers);

  # god-mode's Bash "commit" hook runs on every Bash call, not just commits: it
  # runs `git add -u` (staging unrelated work in whatever repo is current) and
  # `npx --yes biome`, which is an unrelated npm package (the formatter is
  # @biomejs/biome). Its --no-verify check never fires (broken quoting). Drop it.
  godHooks = (lib.importJSON "${god}/config/hooks.json").hooks;
  isGitAddHook = h: lib.hasInfix "git add -u" (h.command or "");
  stripGitAdd = entry: entry // {hooks = builtins.filter (h: !(isGitAddHook h)) entry.hooks;};
  godPreToolUse =
    builtins.filter (e: e.hooks != [])
    (map stripGitAdd godHooks.PreToolUse);
  hooks =
    godHooks
    // {
      PreToolUse =
        godPreToolUse
        ++ [
          {
            # from `rtk init -g`
            matcher = "Bash";
            hooks = [
              {
                type = "command";
                command = "rtk hook claude";
              }
            ];
          }
        ];
    };
in {
  programs.claude-code = {
    enable = true;
    configDir = claudeDir;

    # Merge into the writable settings.json instead of symlinking it, so
    # Claude Code (and Claude Desktop's Code tab) can still save its own
    # settings. Declared keys win on every switch; removing a key here does
    # not remove it from the file.
    mutableSettings = true;
    settings = {
      attribution = {
        commit = "";
        pr = "";
      };
      env = {
        ENABLE_LSP_TOOL = "1";
        # The god-mode hooks already run cozempic. Without these it writes a
        # second copy of its hooks into each project's .claude/settings.json
        # (and the global one), and tries `pip install --upgrade` every
        # session, which cannot work against the Nix-built package.
        COZEMPIC_NO_AUTO_INIT = "1";
        COZEMPIC_NO_GLOBAL_INIT = "1";
        COZEMPIC_NO_AUTO_UPDATE = "1";
      };
      inherit hooks;
      enabledPlugins = {
        "pyright-lsp@claude-plugins-official" = true;
        "rust-analyzer-lsp@claude-plugins-official" = true;
        "context7@claude-plugins-official" = true;
        "superpowers@claude-plugins-official" = true;
        "semgrep@claude-plugins-official" = true;
        "code-review@claude-plugins-official" = true;
        "claude-mem@thedotmack" = true;
        "caveman@caveman" = true;
        "ecc@ecc" = true;
      };
    };

    # Community plugin marketplaces, pinned through flake.lock.
    marketplaces = {
      thedotmack = inputs.claude-mem;
      inherit (inputs) caveman;
      ecc = inputs.everything-claude-code;
    };

    context = lib.concatStringsSep "\n" [
      (builtins.readFile "${god}/config/CLAUDE.md.template")
      codexRouting
      "@RTK.md"
      ""
      "# graphify"
      "- **graphify** (`~/.claude/skills/graphify/SKILL.md`) - any input to knowledge graph. Trigger: `/graphify`"
      "When the user types `/graphify`, use the installed graphify skill or instructions before doing anything else."
    ];

    inherit agentsDir;
    hooksDir = "${god}/hooks"; # serena-*-guard.js
  };

  home = {
    file = {
      # Scripts the god-mode hooks call as ~/.claude/bin/*.sh
      "${claudeDir}/bin" = {
        source = "${god}/bin";
        recursive = true;
      };
      "${claudeDir}/RTK.md".source = "${rtkInit}/RTK.md";
      "${claudeDir}/skills/graphify" = {
        source = graphifySkill;
        recursive = true;
      };
      # Copy into a project root as .claudeignore when wanted.
      "${claudeDir}/claudeignore.template".source = "${god}/config/.claudeignore.template";
    };

    # ~/.claude.json is Claude Code's own state file and changes constantly, so
    # only the mcpServers key is merged in. Declared servers overwrite entries of
    # the same name; servers added by hand are kept.
    activation.claudeMcpServers = lib.hm.dag.entryAfter ["writeBoundary"] ''
      f="$HOME/.claude.json"
      if [[ -v DRY_RUN ]]; then
        echo "Would merge MCP servers into $f"
      else
        [ -s "$f" ] || echo '{}' > "$f"
        tmp=$(mktemp "$f.XXXXXX")
        if ${pkgs.jq}/bin/jq --slurpfile s ${mcpFile} \
            '.mcpServers = ((.mcpServers // {}) * $s[0])' "$f" > "$tmp"; then
          chmod 600 "$tmp"
          mv "$tmp" "$f"
        else
          rm -f "$tmp"
          echo "claudeMcpServers: could not parse $f, left it unchanged" >&2
        fi
      fi
    '';

    packages = with pkgs; [
      codex
      codexDelegate

      # token pipeline
      rtk
      context-mode
      headroom
      graphify
      cozempic
      jcodemunch
      mcp-compressor
      serena

      # used by MCP servers, hooks and plugins
      nodejs
      # claude-mem's worker daemon needs Bun (bun:sqlite); without it the
      # worker never starts and its search/memory tools return nothing.
      bun
      uv
      jq
      semgrep
      pyright
      rust-analyzer

      # formatters the git-commit hook runs on staged files
      ruff
      biome
      gofumpt
      rustfmt
    ];
  };
}
