{
  pkgs,
  kennelInputs,
  rustCheckSetup,
  rustBuild,
  rustToolchain,
}:

{
  buildDenoTask = pkgs.callPackage ./build-deno-task { };

  buildPnpmPackage = pkgs.callPackage ./build-pnpm-package {
    inherit (kennelInputs.importPnpmLock.legacyPackages.${pkgs.stdenv.hostPlatform.system})
      importPnpmLock
      iplConfigHook
      ;
  };

  buildRustService = import ./build-rust-service {
    inherit pkgs;
    inherit (kennelInputs) crane;
    checkSetup = rustCheckSetup;
    build = rustBuild;
    toolchain = rustToolchain;
  };

  buildPythonService = import ./build-python-service {
    inherit pkgs;
    inherit (kennelInputs) uv2nix pyproject-nix pyproject-build-systems;
  };

  inherit
    (pkgs.callPackage ./build-mobile-app.nix {
      mobile = kennelInputs.mobile-apps.lib.mkLib pkgs;
    })
    buildAndroidApp
    buildIosApp
    ;

  buildOptionsDoc = import ./options-doc.nix { inherit pkgs; };
}
