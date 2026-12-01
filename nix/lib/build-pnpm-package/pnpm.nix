# Offline pnpm installs from pnpm-lock.yaml
{
  lib,
  stdenv,
  callPackage,
  nodejs_24,
  pnpm_12,
  autoPatchelfHook,
  importPnpmLock,
  iplConfigHook,
}:

let
  nodejs = nodejs_24;
  pnpm = pnpm_12;
  patchAddons = callPackage ../patch-addons.nix { };

  install =
    {
      pname,
      version,
      src,
    }:
    {
      mitmCache = importPnpmLock {
        inherit pname version;
        lockFile = src + "/pnpm-lock.yaml";
      };
      nativeBuildInputs = [
        nodejs
        pnpm
        iplConfigHook
      ]
      ++ lib.optional stdenv.hostPlatform.isLinux autoPatchelfHook;
      buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.lib ];
      dontAutoPatchelf = true;
      # iplConfigHook expands pnpmInstallFlags as a bash array
      __structuredAttrs = true;
    };
in
{
  inherit
    nodejs
    pnpm
    patchAddons
    install
    ;

  mkNodeModules =
    { name, src }:
    stdenv.mkDerivation (
      install {
        pname = name;
        version = "0";
        inherit src;
      }
      // {
        name = "${name}-node-modules";
        src = lib.fileset.toSource {
          root = src;
          fileset = lib.fileset.fileFilter (
            file:
            lib.elem file.name [
              "package.json"
              "pnpm-lock.yaml"
              "pnpm-workspace.yaml"
              ".npmrc"
            ]
          ) src;
        };
        dontBuild = true;
        dontStrip = true;
        installPhase = ''
          runHook preInstall
          mkdir -p "$out"
          find . -name node_modules -type d -prune -exec cp -r --parents {} "$out" \;
          cd "$out"
          ${patchAddons}
          runHook postInstall
        '';
      }
    );
}
