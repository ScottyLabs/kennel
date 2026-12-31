kennelInputs:
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.scottylabs.rust;
  projectName = config.scottylabs.project.name;
  inherit (pkgs.stdenv) hostPlatform;
  readOnlyKeyId = "GK86a1015b84fc446d260e66b9";

  rustBin = kennelInputs.rust-overlay.lib.mkRustBin { } pkgs.buildPackages;
  # changing this rebuilds every Rust dependency in every project
  nightly = "2026-12-31";
  toolchain = rustBin.nightly.${nightly}.minimal.override {
    extensions = [
      "clippy"
      "rustfmt"
      "rust-analyzer"
      "rust-src"
      "llvm-tools-preview"
      "rustc-codegen-cranelift-preview"
    ];
  };

  mold =
    pkgs.callPackage "${kennelInputs.nixpkgs-mold}/pkgs/by-name/mo/mold-unwrapped/package.nix"
      { };
  linkerFlags = "-C link-arg=-fuse-ld=${if hostPlatform.isLinux then "wild" else "mold"}";

  # TODO: https://github.com/rust-lang/rustc_codegen_cranelift/pull/1749
  rustFlags =
    linkerFlags
    + lib.optionalString (
      hostPlatform.isAarch64 && hostPlatform.isLinux
    ) " -C unsafe-allow-abi-mismatch=target-feature";

  clippyDenyFlags = lib.concatMapStrings (lint: " -D ${lint}") (
    import ../../../lib/build-rust-service/clippy-lints.nix
  );

  cargoSettings.profile.dev.package = lib.genAttrs cfg.cranelift.excludePackages (_: {
    codegen-backend = "llvm";
  });

  build = {
    env = {
      CARGO_PROFILE_DEV_DEBUG = "0";
      CARGO_UNSTABLE_CODEGEN_BACKEND = "true";
      CARGO_UNSTABLE_FEATURE_UNIFICATION = "true";
      CARGO_RESOLVER_FEATURE_UNIFICATION = "workspace";
      CARGO_PROFILE_DEV_CODEGEN_BACKEND = "cranelift";
      CARGO_PROFILE_DEV_TRIM_PATHS = "all";
      CARGO_PROFILE_RELEASE_TRIM_PATHS = "all";
      RUSTFLAGS =
        rustFlags
        # TODO: https://github.com/rust-lang/rustc_codegen_cranelift/issues/1718
        + lib.optionalString hostPlatform.isAarch64 " -Z share-generics=no"
        + " -Z unstable-options --jobs-frontend=8"
        + clippyDenyFlags;
      RUSTDOCFLAGS = rustFlags;
    }
    // lib.optionalAttrs hostPlatform.isLinux {
      "CARGO_TARGET_${hostPlatform.rust.cargoEnvVarTarget}_LINKER" = lib.getExe pkgs.clang;
    };

    nativeBuildInputs =
      if hostPlatform.isLinux then
        [
          pkgs.wild
          pkgs.clang
        ]
      else
        [ mold ];

    cargoConfig = (pkgs.formats.toml { }).generate "cargo-config.toml" cargoSettings;
  };

  # stop cargo from building outside the dev shell
  requireDevShell = pkgs.writeShellApplication {
    name = "require-dev-shell";
    text = ''
      if [ -z "''${SCOTTYLABS_STATE:-}" ]; then
        echo "not in the dev shell, run nix develop first" >&2
        exit 1
      fi
      exec "$@"
    '';
  };

  shellCargoConfig = (pkgs.formats.toml { }).generate "cargo-config.toml" (
    cargoSettings
    // {
      # overridden by RUSTC_WRAPPER (sccache) inside the shell
      build.rustc-wrapper = lib.getExe requireDevShell;
    }
  );

  astGrepConfig = (pkgs.formats.yaml { }).generate "sgconfig.yml" {
    ruleDirs = [ "${./ast-grep}" ];
  };

  inherit (config.scottylabs) root;
  denyConfig = import ../../../lib/build-rust-service/deny.nix {
    inherit pkgs;
    src = root;
  };
in
{
  options.scottylabs.rust = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Enable the Rust toolchain. Adds nightly Rust with
        [cranelift](https://github.com/rust-lang/rustc_codegen_cranelift),
        clippy, rustfmt, the [wild](https://github.com/davidlattimore/wild)
        linker ([mold](https://github.com/rui314/mold) on macOS), and
        [sccache](https://github.com/mozilla/sccache). Runs clippy,
        [cargo-nextest](https://nexte.st), [cargo-machete](https://github.com/bnjbvr/cargo-machete),
        [cargo-deny](https://embarkstudios.github.io/cargo-deny/), and kennel's
        [ast-grep](https://ast-grep.github.io) rules on every commit.
      '';
    };

    nativeBuildInputs = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = ''
        Extra packages for crates that link C libraries (e.g.
        `[ pkgs.pkg-config pkgs.openssl ]`). Prefer `rustls` over `native-tls`
        for TLS (e.g.
        `reqwest = { default-features = false, features = ["rustls-tls"] }`) to
        avoid needing OpenSSL.
      '';
    };

    cranelift.excludePackages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "aws-lc-sys"
        "aws-lc-rs"
        "rustls"
        "zmij"
        "secretspec"
        "linkme"
      ];
      description = "Crates built with LLVM instead of cranelift";
    };

    toolchain = lib.mkOption {
      type = lib.types.package;
      default = toolchain;
      defaultText = lib.literalMD "nightly-${nightly} with every component the shell needs";
      readOnly = true;
      description = "The Rust toolchain for the dev shell and `buildRustService`";
    };

    build = lib.mkOption {
      type = lib.types.attrs;
      default = build;
      readOnly = true;
      internal = true;
      description = "Environment, linker packages, and cargo config shared by the dev shell and `buildRustService`";
    };

    checkSetup = {
      setup = lib.mkOption {
        type = lib.types.lines;
        default = "";
        internal = true;
        description = "Shell run before `buildRustService`'s `test` check and `mutants` build, to start the services their tests use.";
      };

      nativeBuildInputs = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
        internal = true;
        description = "Extra build tools for `buildRustService`'s `test` check and `mutants` build.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    scottylabs.shell = {
      packages = [
        toolchain
        pkgs.sccache
        pkgs.cargo-nextest
      ]
      ++ build.nativeBuildInputs
      ++ lib.optional hostPlatform.isDarwin pkgs.libiconv
      ++ cfg.nativeBuildInputs;

      env = build.env // {
        CARGO_REGISTRY_GLOBAL_MIN_PUBLISH_AGE = "3 days";
        CARGO_UNSTABLE_SHARED_OBJECT_STORAGE = "true";
        RUST_LOG = "${builtins.replaceStrings [ "-" ] [ "_" ] projectName}=debug";
        RUSTC_WRAPPER = lib.getExe pkgs.sccache;
        SCCACHE_BUCKET = "sccache";
        SCCACHE_CLIENT_SIDE = "1";
        SCCACHE_ENDPOINT = "https://s3.scottylabs.org";
        SCCACHE_REGION = "us-east-1";
      };

      exports = ''
        export CARGO_TARGET_DIR="$SCOTTYLABS_STATE/target"
        export CARGO_INSTALL_ROOT="$SCOTTYLABS_STATE/cargo-install"
        export PATH="$PATH:$CARGO_INSTALL_ROOT/bin:''${CARGO_HOME:-$HOME/.cargo}/bin"
        export SCCACHE_BASEDIRS="$HOME"
        export AWS_ACCESS_KEY_ID="''${AWS_ACCESS_KEY_ID:-${readOnlyKeyId}}"
        export AWS_SECRET_ACCESS_KEY="''${AWS_SECRET_ACCESS_KEY:-298e02b2ee7eb97c8112ee97876feea9894e7916457efee2fbf255ffdb676b38}" # gitleaks:allow nosemgrep: detected-aws-secret-access-key
      '';

      # upgrade the read-only sccache key when OpenBao answers
      hook = ''
        if [ "$AWS_ACCESS_KEY_ID" = ${readOnlyKeyId} ] && _ak=$(${lib.getExe' pkgs.openbao "bao"} kv get -field=AWS_ACCESS_KEY_ID secret/shared/sccache 2>/dev/null); then
          export AWS_ACCESS_KEY_ID=$_ak
          export AWS_SECRET_ACCESS_KEY=$(${lib.getExe' pkgs.openbao "bao"} kv get -field=AWS_SECRET_ACCESS_KEY secret/shared/sccache)
        fi
        unset _ak
      '';

      files.".cargo/config.toml" = shellCargoConfig;
    };

    treefmt.programs.rustfmt = {
      enable = true;
      package = toolchain;
    };

    # buildRustService checks already run these against cached dependencies
    scottylabs.hooksCheck.skip = [
      "clippy"
      "cargo-nextest"
      "cargo-deny"
    ];

    pre-commit.settings.hooks = {
      clippy = {
        enable = true;
        packageOverrides = {
          cargo = toolchain;
          clippy = toolchain;
        };
        files = "\\.(rs|toml)$";
        settings = {
          offline = false;
          denyWarnings = true;
          extraArgs = "--all-targets --config 'build.warnings=\"deny\"'";
        };
      };
      cargo-nextest = {
        enable = true;
        name = "cargo-nextest";
        entry = "cargo nextest run --no-tests=pass";
        files = "\\.(rs|toml)$";
        pass_filenames = false;
        language = "system";
      };
      cargo-machete = {
        enable = true;
        name = "cargo-machete";
        entry = lib.getExe pkgs.cargo-machete;
        files = "Cargo\\.toml$";
        pass_filenames = false;
        language = "system";
      };
      cargo-deny = {
        enable = builtins.pathExists (root + "/Cargo.toml");
        name = "cargo-deny";
        entry = "${lib.getExe pkgs.cargo-deny} --locked --config ${denyConfig} check bans licenses";
        files = "(Cargo\\.(toml|lock)|deny\\.toml)$";
        pass_filenames = false;
        language = "system";
      };
      ast-grep-rust = {
        enable = true;
        name = "ast-grep-rust";
        entry = "${lib.getExe pkgs.ast-grep} scan --config ${astGrepConfig}";
        files = "\\.rs$";
        language = "system";
      };
    };
  };
}
