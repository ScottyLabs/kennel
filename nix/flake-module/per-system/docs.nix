{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.scottylabs;
  inherit (cfg.docs) generated;
  inherit (cfg.project) name;

  dir = cfg.root + "/sites/docs";
  src = builtins.path {
    name = "${name}-docs-src";
    path = dir;
  };
in
{
  options.scottylabs.docs.generated = lib.mkOption {
    type = lib.types.attrsOf lib.types.package;
    default = { };
    example = lib.literalExpression ''{ "src/reference/generated" = config.packages.api-reference; }'';
    description = "Generated files copied into `sites/docs` before the site is built";
  };

  config = lib.mkIf (builtins.pathExists dir) {
    sites.docs = {
      package = pkgs.runCommand "${name}-docs" { nativeBuildInputs = [ pkgs.zensical ]; } ''
        cp -r --no-preserve=mode ${src} docs
        ${lib.optionalString (generated != { }) ''
          cp -rL --no-preserve=mode ${config.packages.docs-generated}/. docs
        ''}
        cd docs
        zensical build
        cp -r site $out
      '';
      customDomain = "docs.${name}.scottylabs.org";
    };

    packages = lib.mkIf (generated != { }) {
      docs-generated = pkgs.linkFarm "${name}-docs-generated" generated;
    };

    scottylabs.shell = {
      packages = [ pkgs.zensical ];
      scripts.docs =
        lib.optionalString (generated != { }) ''
          generated=$(nix build .#docs-generated --no-link --print-out-paths)
          ${lib.concatMapStrings (path: ''
            ln -sfn "$generated/${path}" "sites/docs/${path}"
          '') (lib.attrNames generated)}
        ''
        + "cd sites/docs && zensical serve";
    };
  };
}
