{
  lib,
  root,
  files,
  ...
}:

let
  configs = lib.filter (
    file:
    lib.elem (baseNameOf file) [
      ".oxfmtrc.json"
      ".oxfmtrc.jsonc"
      "oxfmt.config.ts"
      "oxfmt.config.mts"
    ]
  ) files;
  ignoring = lib.filter (
    file: lib.hasInfix "ignorePatterns" (builtins.readFile "${root}/${file}")
  ) configs;
in
map (file: "${file}: remove, kennel configures oxfmt") configs
++ map (file: "${file}: move ignorePatterns to treefmt.programs.oxfmt.excludes") ignoring
