{
  lib,
  cfg,
  ...
}:

let
  trusted = [
    "pg_jsonschema"
    "pg_uuidv7"
    "vector"
    "postgis"
  ];
in
map (
  extension:
  "scottylabs.postgres.extensions: kennel doesn't trust ${extension}; it only trusts ${lib.concatStringsSep ", " (lib.init trusted)}, and ${lib.last trusted}"
) (lib.subtractLists trusted cfg.kennel.postgresExtensions)
