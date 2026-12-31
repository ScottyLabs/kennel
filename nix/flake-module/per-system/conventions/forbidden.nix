{
  lib,
  cfg,
  exists,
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
in
lib.optionals cfg.rust.enable (
  map (file: "${file}: remove, kennel pins the toolchain") toolchains
  ++ map (file: "${file}: remove, kennel configures cargo") cargoConfigs
)
