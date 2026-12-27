# Options references generated from module declarations, pulled into the reference pages as snippets
{
  pkgs,
  helpers,
  inputs,
}:

let
  repoUrl = "https://git.cmu.dev/ScottyLabs/kennel/src/branch/main";

  flakeOptionsMd = helpers.buildOptionsDoc {
    module.imports = import ../../nix/flake-module/per-system inputs;
    subtree = options: {
      inherit (options)
        scottylabs
        services
        sites
        tools
        ;
    };
    root = ../..;
    inherit repoUrl;
  };

  nixosOptionsMd = helpers.buildOptionsDoc {
    module = ../../nix/nixos.nix;
    subtree = options: options.services.kennel;
    root = ../..;
    inherit repoUrl;
  };
in
pkgs.runCommand "kennel-options-reference" { } ''
  mkdir $out
  cp ${flakeOptionsMd} $out/flake-options.md
  cp ${nixosOptionsMd} $out/nixos-module.md
''
