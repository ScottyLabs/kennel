{
  lib,
  cfg,
  exists,
  readJSON,
  ...
}:

let
  normalize = path: lib.removeSuffix "/" (lib.removeSuffix "/**" (lib.removePrefix "./" path));
  quoted = lib.concatMapStringsSep ", " (path: "\"${path}\"");

  denoConfig = lib.findFirst exists "deno.json" [
    "deno.json"
    "deno.jsonc"
  ];
  excludes = [ ".scottylabs" ] ++ lib.remove "." (map normalize cfg.deno.dirs);
  excluded = lib.optionals (exists denoConfig) (map normalize ((readJSON denoConfig).exclude or [ ]));
  unexcluded = lib.filter (
    dir: !lib.any (pattern: dir == pattern || lib.hasPrefix "${pattern}/" dir) excluded
  ) excludes;
in
lib.optional (
  cfg.deno.enable && !cfg.deno.svelte.enable && unexcluded != [ ]
) "${denoConfig}: add ${quoted unexcluded} to \"exclude\""
