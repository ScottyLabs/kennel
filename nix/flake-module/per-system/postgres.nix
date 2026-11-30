kennelInputs:
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.scottylabs.postgres;
  projectName = config.scottylabs.project.name;
  package = pkgs.postgresql_19;
  extensions = package.pkgs // {
    inherit
      (kennelInputs.nixpkgs-pg_jsonschema.legacyPackages.${pkgs.stdenv.hostPlatform.system}.postgresql_19.pkgs
      )
      pg_jsonschema
      ;
  };
  postgres = package.withPackages (_: cfg.extensions extensions);

  sqlNames = {
    pgvector = "vector";
  };
  sqlName = pkg: sqlNames.${lib.getName pkg} or (lib.getName pkg);

  # a throwaway database for tests in checks
  checkSetup = {
    nativeBuildInputs = [ postgres ];
    setup = ''
      initdb --no-instructions --auth=trust -D "$TMPDIR/postgres-data" >/dev/null
      mkdir -p "$TMPDIR/postgres"
      pg_ctl -D "$TMPDIR/postgres-data" -l "$TMPDIR/postgres.log" -o "-k $TMPDIR/postgres -c listen_addresses=" -w start >/dev/null
      createdb -h "$TMPDIR/postgres" ${lib.escapeShellArg projectName}
      export DATABASE_URL="postgresql:///${projectName}?host=$TMPDIR/postgres"
      export PGUSER="$(id -un)"
    '';
  };
in
{
  options.scottylabs.postgres = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Run PostgreSQL 19 locally over a Unix socket, with a database named
        after `scottylabs.project.name`, and export `DATABASE_URL`. The `hooks`
        check, `buildRustService`'s `test` check, and its `mutants` build each
        get an empty database of their own the same way. Kennel provisions a
        database for each deployment.
      '';
    };

    extensions = lib.mkOption {
      type = lib.types.functionTo (lib.types.listOf lib.types.package);
      default = e: [ e.pg_uuidv7 ];
      defaultText = lib.literalExpression "e: [ e.pg_uuidv7 ]";
      description = "PostgreSQL extensions as a function of the extensions set, used locally and in deployed databases";
    };
  };

  config = lib.mkIf cfg.enable {
    scottylabs = {
      hooksCheck = checkSetup;
      rust.checkSetup = checkSetup;

      shell = {
        packages = [ postgres ];
        exports = ''
          export DATABASE_URL="postgresql:///${projectName}?host=$SCOTTYLABS_RUNTIME/postgres"
          # initdb's superuser
          export PGUSER="$(id -un)"
        '';
      };

      processes = {
        postgres = {
          run = ''
            # Clusters don't open across major versions
            data="$SCOTTYLABS_STATE/postgres-${package.psqlSchema}"
            mkdir -p "$SCOTTYLABS_RUNTIME/postgres"
            if [ ! -s "$data/PG_VERSION" ]; then
              ${postgres}/bin/initdb --no-instructions --auth=trust -D "$data"
            fi
            exec ${postgres}/bin/postgres -D "$data" -k "$SCOTTYLABS_RUNTIME/postgres" -c listen_addresses=""
          '';
          ready = ''${postgres}/bin/pg_isready -q -h "$SCOTTYLABS_RUNTIME/postgres" -d postgres'';
          stopSignal = "SIGINT";
        };

        postgres-setup = {
          run = ''
            host="$SCOTTYLABS_RUNTIME/postgres"
            if [ -z "$(${postgres}/bin/psql -h "$host" -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '${projectName}'")" ]; then
              ${postgres}/bin/createdb -h "$host" ${lib.escapeShellArg projectName}
            fi
          '';
          depends = [ "postgres" ];
          oneshot = true;
        };
      };

      kennel = {
        resources = [ "postgres" ];
        postgresExtensions = map sqlName (cfg.extensions extensions);
      };
    };
  };
}
