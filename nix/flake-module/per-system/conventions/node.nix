{
  lib,
  cfg,
  exists,
  ...
}:

let
  at = dir: file: if dir == "." then file else "${lib.removeSuffix "/" dir}/${file}";

  dirViolations =
    dir:
    map (file: "${at dir file}: missing") (
      lib.filter (file: !exists (at dir file)) [
        "package.json"
        "pnpm-lock.yaml"
        "tsconfig.json"
      ]
    )
    ++ map (file: "${at dir file}: remove, kennel installs with pnpm") (
      lib.filter (file: exists (at dir file)) [
        "package-lock.json"
        "yarn.lock"
        "bun.lock"
      ]
    );
in
lib.optionals cfg.node.enable (
  lib.optional cfg.deno.enable "flake.nix: enable scottylabs.deno or scottylabs.node, not both"
  ++ lib.concatMap dirViolations cfg.node.dirs
)
