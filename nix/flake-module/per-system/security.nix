{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.scottylabs.security;
  packagesOf = kind: lib.mapAttrs' (name: t: lib.nameValuePair "${kind}-${name}" t.package);
  semgrep = "${lib.getExe' pkgs.semgrep "semgrep"} --config auto --error";
in
{
  options.scottylabs.security.vulnix = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Scan the runtime closure of every package in `vulnix.packages` against
        NVD CVEs via [vulnix](https://github.com/nix-community/vulnix). List
        accepted matches in `vulnix.whitelist`.
      '';
    };

    whitelist = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Path or URL to a TOML whitelist of accepted CVE matches, passed as `vulnix -w`";
    };

    packages = lib.mkOption {
      type = lib.types.attrsOf lib.types.package;
      description = "Packages to scan, keyed by name; kennel adds every service, site, and tool";
    };
  };

  config = {
    pre-commit.settings.hooks.semgrep = {
      enable = true;
      name = "semgrep";
      entry = semgrep;
      excludes = [ "^\\.forgejo/" ];
      types = [ "text" ];
      language = "system";
      require_serial = true;
    };

    scottylabs = {
      hooksCheck.skip = [ "semgrep" ]; # needs network

      security.vulnix.packages =
        packagesOf "service" config.services
        // packagesOf "site" config.sites
        // packagesOf "tool" config.tools;

      ci.checks = lib.mkMerge [
        {
          # TODO: https://github.com/google/osv-scalibr/issues/1780
          osv-scanner = ''
            rc=0
            ${lib.getExe pkgs.osv-scanner} scan source . || rc=$?
            [ "$rc" -eq 0 ] || [ "$rc" -eq 128 ]
          '';
          semgrep = "${semgrep} --exclude .forgejo .";
        }
        (lib.mkIf (cfg.vulnix.enable && cfg.vulnix.packages != { }) {
          vulnix = "${lib.getExe pkgs.vulnix} --closure ${
            lib.optionalString (cfg.vulnix.whitelist != null) "-w ${lib.escapeShellArg cfg.vulnix.whitelist}"
          } ${lib.escapeShellArgs (builtins.attrValues cfg.vulnix.packages)}";
        })
      ];
    };
  };
}
