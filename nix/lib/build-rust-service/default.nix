{
  pkgs,
  crane,
  checkSetup,
  toolchain,
  build,
}:

{
  src,
  pname ? null,
  version ? null,
  paths ? null,
  extraSources ? [ ],
  nativeBuildInputs ? [ ],
  buildInputs ? [ ],
  buildArgs ? { },
}:

let
  craneLib = (crane.mkLib pkgs).overrideToolchain toolchain;
  fromToml = craneLib.crateNameFromCargoToml { cargoToml = src + "/Cargo.toml"; };

  hasDenyToml = builtins.pathExists (src + "/deny.toml");

  denyConfig = import ./deny.nix { inherit pkgs src; };

  scopedSrc =
    if paths == null then
      src
    else
      pkgs.lib.fileset.toSource {
        root = src;
        fileset = pkgs.lib.fileset.unions (
          [
            (src + "/Cargo.toml")
            (src + "/Cargo.lock")
          ]
          ++ map (p: src + "/${p}") (paths ++ extraSources)
          ++ pkgs.lib.optional hasDenyToml (src + "/deny.toml")
        );
      };

  extraPrefixes = map (p: "${toString src}/${p}") extraSources;
  isExtraSource =
    path: pkgs.lib.any (prefix: path == prefix || pkgs.lib.hasPrefix "${prefix}/" path) extraPrefixes;

  commonArgs = build.env // {
    src = pkgs.lib.cleanSourceWith {
      src = scopedSrc;
      filter = path: type: craneLib.filterCargoSources path type || isExtraSource (toString path);
    };
    pname = if pname != null then pname else fromToml.pname;
    version = if version != null then version else fromToml.version;
    strictDeps = true;
    nativeBuildInputs = nativeBuildInputs ++ build.nativeBuildInputs;
    inherit buildInputs;
    cargoExtraArgs = buildArgs.cargoExtraArgs or "--locked";
    postPatch = ''
      install -Dm644 ${build.cargoConfig} .cargo/config.toml
    '';
  };

  cargoArtifacts = craneLib.buildDepsOnly commonArgs;

  # cargo-mutants builds the dev profile, keep deps cached across commits
  mutantsArgs = commonArgs // {
    CARGO_PROFILE = "";
  };
  mutantsArtifacts = craneLib.buildDepsOnly mutantsArgs;

  testArgs = {
    preConfigure = checkSetup.setup;
    # the sandbox has no system CA store for TLS clients built in tests
    SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
  };

  package = craneLib.buildPackage (
    commonArgs
    // {
      inherit cargoArtifacts;
      doCheck = false;
      meta.mainProgram = commonArgs.pname;
    }
    // buildArgs
  );
in
package
// {
  passthru = (package.passthru or { }) // {
    checks = {
      clippy = craneLib.cargoClippy (
        commonArgs
        // {
          inherit cargoArtifacts;
          cargoClippyExtraArgs = "--all-targets -- --deny warnings";
          CARGO_BUILD_WARNINGS = "deny";
        }
      );
      test = craneLib.cargoNextest (
        commonArgs
        // testArgs
        // {
          inherit cargoArtifacts;
          nativeBuildInputs = commonArgs.nativeBuildInputs ++ checkSetup.nativeBuildInputs;
          cargoNextestExtraArgs = "--no-tests=pass";
        }
      );
      deny = craneLib.cargoDeny (
        commonArgs
        // {
          cargoExtraArgs = "--locked";
          cargoDenyChecks = "bans licenses";
          cargoDenyExtraArgs = "--offline" + pkgs.lib.optionalString (!hasDenyToml) " --config ${denyConfig}";
        }
      );
    };
    mutants = craneLib.mkCargoDerivation (
      mutantsArgs
      // testArgs
      // {
        cargoArtifacts = mutantsArtifacts;
        pnameSuffix = "-mutants";
        nativeBuildInputs =
          commonArgs.nativeBuildInputs
          ++ checkSetup.nativeBuildInputs
          ++ [
            pkgs.cargo-mutants
            pkgs.cargo-nextest
          ];
        buildPhaseCargoCommand = "cargo mutants --in-place --no-shuffle --test-tool nextest";
        installPhaseCommand = "cp -r mutants.out $out";
        doInstallCargoArtifacts = false;
      }
    );
  };
}
