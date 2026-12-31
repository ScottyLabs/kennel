{
  lib,
  cfg,
  exists,
  files,
  ...
}:

let
  toolchains = lib.filter exists [
    "rust-toolchain"
    "rust-toolchain.toml"
  ];
  cargoConfigs = lib.filter exists [
    ".cargo/config"
    ".cargo/config.toml"
  ];
  prekConfigs = lib.filter (
    file:
    lib.elem (baseNameOf file) [
      ".pre-commit-config.yaml"
      ".pre-commit-config.yml"
      "prek.toml"
    ]
  ) files;
in
map (file: "${file}: remove, kennel configures prek") prekConfigs
++ lib.optionals cfg.rust.enable (
  map (file: "${file}: remove, kennel pins the toolchain") toolchains
  ++ map (file: "${file}: remove, kennel configures cargo") cargoConfigs
)
