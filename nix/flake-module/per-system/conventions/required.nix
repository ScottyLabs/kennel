{ lib, exists, ... }:

map (file: "${file}: missing") (
  lib.filter (file: !exists file) [
    ".forgejo/workflows/ci.yml"
    "sites/docs/zensical.toml"
  ]
)
