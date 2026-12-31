kennelInputs:
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.scottylabs;
  enable = cfg.deno.enable || cfg.node.enable;

  tsrsLint =
    lib.getExe' kennelInputs.nixpkgs-tsrs.legacyPackages.${pkgs.stdenv.hostPlatform.system}.tsrs
      "tsrs-lint";

  oxlint = import ./oxlint {
    inherit pkgs kennelInputs;
    react = cfg.deno.react.enable;
  };
in
{
  config = lib.mkIf enable {
    scottylabs = {
      hooksCheck.setup = ''
        export OXLINT_TSGOLINT_PATH=${tsrsLint}
        mkdir -p .scottylabs
        ln -s ${oxlint.bundle} .scottylabs/oxlint
      '';

      shell = {
        env.OXLINT_TSGOLINT_PATH = tsrsLint;

        # Create a stable path for .oxlintrc.json to extend
        files.".scottylabs/oxlint" = oxlint.bundle;
      };
    };

    pre-commit.settings.hooks = {
      oxlint = {
        enable = true;
        package = oxlint.wrapper;
        args = [ "--no-error-on-unmatched-pattern" ];
        types_or = [
          "javascript"
          "jsx"
          "ts"
          "tsx"
          "svelte"
        ];
        settings.fix = [ "safe" ];
      };
    };
  };
}
