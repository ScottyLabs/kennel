kennelInputs:
{
  lib,
  config,
  pkgs,
  system,
  ...
}:

let
  cfg = config.scottylabs;

  # ast-grep config for comment-wrap
  commentWrapConfig = (pkgs.formats.yaml { }).generate "sgconfig.yml" {
    ruleDirs = [ "${./comment-wrap}" ];
    customLanguages.toml = {
      libraryPath = "${pkgs.tree-sitter-grammars.tree-sitter-toml}/parser";
      extensions = [ "toml" ];
    };
    languageGlobs.json = [ "*.jsonc" ];
  };

  oxfmtConfig = (pkgs.formats.json { }).generate "oxfmtrc.json" {
    # Unwrap paragraphs like comment-wrap does for comments
    proseWrap = "never";
    # Defaults are explicit because unset options fall back to .editorconfig
    endOfLine = "lf";
    insertFinalNewline = true;
    printWidth = 120;
    singleQuote = false;
    sortImports = true;
    tabWidth = 4;
    useTabs = false;
    overrides = [
      {
        files = [
          "*.json"
          "*.json5"
          "*.jsonc"
          "*.md"
          "*.toml"
          "*.yaml"
          "*.yml"
        ];
        options.tabWidth = 2;
      }
    ];
  };
in
{
  options.scottylabs.hooksCheck = {
    skip = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      internal = true;
      description = "Hook ids to leave out of the `hooks` check.";
    };

    setup = lib.mkOption {
      type = lib.types.lines;
      default = "";
      internal = true;
      description = ''
        Shell run in the `hooks` check before the hooks, from the project root,
        to stage the dependencies the hooks read without the network.
      '';
    };

    nativeBuildInputs = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      internal = true;
      description = "Extra build tools for the `hooks` check.";
    };

    buildInputs = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      internal = true;
      description = "Extra libraries for the `hooks` check.";
    };
  };

  config = {
    treefmt = {
      projectRootFile = "flake.nix";
      flakeCheck = false; # already covered by the hooks check
      programs = {
        nixfmt.enable = true;
        oxfmt = {
          enable = true;
          package =
            kennelInputs.nixpkgs-oxfmt.legacyPackages.${pkgs.stdenv.hostPlatform.system}.oxfmt-minimal;
          # oxfmt supports a wider set than what treefmt assigns it by default.
          # Just give it everything and let it skip what it doesn't support.
          includes = [ "*" ];
        };
      };

      settings.formatter.oxfmt.options = [
        "--no-error-on-unmatched-pattern"
        "-c"
        "${oxfmtConfig}"
      ];

      settings.formatter.comment-wrap = {
        command = lib.getExe pkgs.python3;
        options = [
          "${./comment-wrap/comment_wrap.py}"
          (lib.getExe pkgs.ast-grep)
          "${commentWrapConfig}"
        ];
        includes = [
          "*.rs"
          "*.nix"
          "*.py"
          "*.pyi"
          "*.ts"
          "*.mts"
          "*.cts"
          "*.tsx"
          "*.js"
          "*.jsx"
          "*.mjs"
          "*.cjs"
          "*.yml"
          "*.yaml"
          "*.sh"
          "*.bash"
          "*.toml"
          "*.jsonc"
        ];
      };
    };

    # pre-commit hooks in the build sandbox
    checks = lib.mkIf (system == "x86_64-linux") {
      hooks = config.pre-commit.settings.run.overrideAttrs (old: {
        name = "${cfg.project.name}-hooks";
        nativeBuildInputs = old.nativeBuildInputs ++ cfg.hooksCheck.nativeBuildInputs;
        buildInputs = old.buildInputs ++ cfg.hooksCheck.buildInputs;
        SKIP = lib.concatStringsSep "," cfg.hooksCheck.skip;
        # the sandbox has no system CA store for TLS clients built in tests
        SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
        preConfigure = ''
          mkdir -p .scottylabs
          ${cfg.hooksCheck.setup}
        '';
      });
    };

    pre-commit = {
      check.enable = false;

      settings = {
        package = pkgs.prek;
        configPath = ".scottylabs/pre-commit-config.yaml";

        hooks = {
          treefmt.enable = true;
          statix.enable = true;
          deadnix.enable = true;
          nib = {
            enable = true;
            name = "nib";
            entry = "${lib.getExe kennelInputs.nib.packages.${system}.default} check";
            files = "\\.nix$";
            excludes = [ "^\\.tack/default\\.nix$" ];
            language = "system";
          };
          gitleaks.enable = true;
          shellcheck.enable = true;
          editorconfig-checker.enable = cfg.editorconfig.enable;
          commitizen = {
            inherit (cfg.conventionalCommits) enable;
            # TODO: https://github.com/NixOS/nixpkgs/pull/596739
            package = pkgs.commitizen.overridePythonAttrs (old: {
              pythonRelaxDeps = (old.pythonRelaxDeps or [ ]) ++ [ "deprecated" ];
              disabledTests = (old.disabledTests or [ ]) ++ [ "test_breaking_change_content_v1_beta" ];
            });
          };

          # TODO: https://github.com/cachix/git-hooks.nix/issues/728
          taplo-check = {
            enable = true;
            name = "taplo-check";
            entry = "${pkgs.taplo}/bin/taplo check";
            types = [ "toml" ];
            pass_filenames = true;
            language = "system";
          };

          block-ai-coauthors = {
            enable = true;
            name = "block-ai-coauthors";
            entry = lib.getExe (
              pkgs.writeShellApplication {
                name = "block-ai-coauthors";
                runtimeInputs = [ pkgs.gnugrep ];
                text = ''
                  if grep -iqE '^[[:space:]]*co-authored-by:.*(claude|cursor|copilot|codex)' "$1"; then
                    echo "AI tool co-author trailers are not allowed. Remove the Co-authored-by line." >&2
                    exit 1
                  fi
                '';
              }
            );
            stages = [ "commit-msg" ];
          };

          block-ai-slop = {
            enable = true;
            name = "block-ai-slop";
            entry = lib.getExe (
              pkgs.writeShellApplication {
                name = "block-ai-slop";
                runtimeInputs = [ pkgs.ripgrep ];
                text = ''
                  [ "$#" -eq 0 ] && exit 0
                  if rg --color=never -n '[\x{2012}-\x{2015}\x{2018}\x{2019}\x{201A}\x{201C}\x{201D}\x{201E}\x{2026}\x{2190}-\x{2194}\x{21D0}\x{21D2}\x{21D4}\x{279C}\x{27A1}\x{2713}\x{2714}\x{2705}\x{2611}\x{2717}\x{2718}\x{2715}\x{2716}\x{274C}]' "$@"; then
                    echo "Non-ASCII characters are not allowed (em and en dashes, smart quotes, ellipsis, arrows, check and x marks). Replace them with plain ASCII." >&2
                    exit 1
                  fi
                '';
              }
            );
            types = [ "text" ];
            language = "system";
          };

          # stop before other hooks when committing outside the dev shell
          dev-shell = {
            enable = true;
            name = "dev-shell";
            entry = lib.getExe (
              pkgs.writeShellApplication {
                name = "require-dev-shell";
                text = ''
                  if [ -z "''${SCOTTYLABS_STATE:-}" ]; then
                    echo "not in the dev shell, run nix develop first" >&2
                    exit 1
                  fi
                '';
              }
            );
            pass_filenames = false;
            always_run = true;
            fail_fast = true;
            before = lib.remove "dev-shell" (lib.attrNames config.pre-commit.settings.hooks);
            language = "system";
          };
        };
      };
    };

    scottylabs.hooksCheck.skip = [ "dev-shell" ]; # skipped in CI

    scottylabs.shell = {
      # treefmt with the hook's config
      packages = [ config.treefmt.build.wrapper ];

      # .git/hooks call prek by store path
      hook = ''
        ${config.pre-commit.installationScript}
        mkdir -p "$SCOTTYLABS_STATE/gcroots"
        nix-store --add-root "$SCOTTYLABS_STATE/gcroots/prek" --realise ${config.pre-commit.settings.package} >/dev/null
      '';
    };
  };
}
