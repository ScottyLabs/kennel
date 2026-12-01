# Builds a pnpm project (or workspace member) with deps from pnpm-lock.yaml
{
  lib,
  stdenv,
  callPackage,
  importPnpmLock,
  iplConfigHook,
}:

{
  src,
  # Workspace member subdir under src ("." for a single-project src)
  cwd ? ".",
  pname,
  version ? "0.1.0",
  script ? "build",
  output ? "dist",
}:

let
  pnpmLib = callPackage ./pnpm.nix { inherit importPnpmLock iplConfigHook; };
in
stdenv.mkDerivation (
  pnpmLib.install { inherit pname version src; }
  // {
    inherit pname version src;

    preBuild = pnpmLib.patchAddons;

    buildPhase = ''
      runHook preBuild
      pnpm --dir ${lib.escapeShellArg cwd} run ${lib.escapeShellArg script}
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      cp -r ${lib.escapeShellArg "${cwd}/${output}"} "$out"
      runHook postInstall
    '';
  }
)
