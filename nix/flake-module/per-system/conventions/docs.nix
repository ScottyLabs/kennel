{
  lib,
  exists,
  ...
}:

lib.optional (!exists "sites/docs/zensical.toml") "sites/docs/zensical.toml: missing"
