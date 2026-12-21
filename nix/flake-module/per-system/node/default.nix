kennelInputs:
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.scottylabs.node;
  inherit (config.scottylabs) root;

  pnpmLib = pkgs.callPackage ../../../lib/build-pnpm-package/pnpm.nix {
    inherit (kennelInputs.importPnpmLock.legacyPackages.${pkgs.stdenv.hostPlatform.system})
      importPnpmLock
      iplConfigHook
      ;
  };

  inDirs =
    command:
    lib.concatMapStrings (dir: ''
      (cd ${lib.escapeShellArg dir} && ${command})
    '') cfg.dirs;

  typecheck = pkgs.writeShellApplication {
    name = "tsrs-check";
    runtimeInputs = [
      kennelInputs.nixpkgs-tsrs.legacyPackages.${pkgs.stdenv.hostPlatform.system}.tsrs
    ];
    text = inDirs "tsrs --noEmit --fast";
  };

  vitest = pkgs.writeShellApplication {
    name = "vitest-run";
    runtimeInputs = [ pnpmLib.nodejs ];
    text = inDirs "if [ -x node_modules/.bin/vitest ]; then node_modules/.bin/vitest run --passWithNoTests; fi";
  };
in
{
  options.scottylabs.node = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Enable Node.js and pnpm. On every commit, oxlint and oxfmt check the
        code, tsrs type-checks it, and Vitest runs its tests. A root
        `.oxlintrc.json` must extend `.scottylabs/oxlint/oxlintrc.json`.
      '';
    };

    dirs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "." ];
      description = ''
        Directories, relative to the project root, with a `package.json`,
        `pnpm-lock.yaml`, and `tsconfig.json`. `pnpm install` runs in each on
        shell entry.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    scottylabs = {
      hooksCheck = {
        nativeBuildInputs = [ pnpmLib.nodejs ];
        setup = lib.concatImapStrings (i: dir: ''
          cp -r ${
            pnpmLib.mkNodeModules {
              name = "${config.scottylabs.project.name}-${toString i}";
              src = /. + builtins.unsafeDiscardStringContext "${root}/${dir}";
            }
          }/. ${lib.escapeShellArg dir}/
          find ${lib.escapeShellArg dir} -name node_modules -type d -prune -exec chmod -R u+w {} +
        '') cfg.dirs;
      };

      shell = {
        packages = [
          pnpmLib.nodejs
          pnpmLib.pnpm
        ];

        env.pnpm_config_pm_on_fail = "ignore";

        hook = lib.concatMapStrings (dir: ''
          (cd "$SCOTTYLABS_ROOT"/${lib.escapeShellArg dir} && pnpm install)
        '') cfg.dirs;
      };
    };

    pre-commit.settings.hooks = {
      tsrs = {
        enable = true;
        name = "tsrs";
        entry = lib.getExe typecheck;
        files = "\\.(ts|tsx|mts|cts)$";
        pass_filenames = false;
      };
      vitest = {
        enable = true;
        name = "vitest";
        entry = lib.getExe vitest;
        files = "\\.(ts|tsx|mts|cts|js|mjs|cjs|jsx)$";
        pass_filenames = false;
      };
    };
  };
}
