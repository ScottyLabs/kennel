{
  lib,
  cfg,
  readJSON,
  exists,
  files,
  ...
}:

let
  normalize = path: lib.removeSuffix "/" (lib.removeSuffix "/**" (lib.removePrefix "./" path));

  oxlintConfigs = [
    ".oxlintrc.json"
    ".oxlintrc.jsonc"
    "oxlint.config.ts"
    "oxlint.config.mts"
  ];
  strayOxlint = lib.filter (
    file: file != ".oxlintrc.json" && lib.elem (baseNameOf file) oxlintConfigs
  ) files;

  kennelOxlint = "./.scottylabs/oxlint/oxlintrc.json";
  extends = map (path: "./${normalize path}") (
    lib.toList ((readJSON ".oxlintrc.json").extends or [ ])
  );
in
lib.optionals (cfg.deno.enable || cfg.node.enable) (
  map (file: "${file}: move these settings into \"overrides\" in the root .oxlintrc.json") strayOxlint
  ++ lib.optional (
    exists ".oxlintrc.json" && !lib.elem kennelOxlint extends
  ) ".oxlintrc.json: add \"${kennelOxlint}\" to \"extends\""
)
