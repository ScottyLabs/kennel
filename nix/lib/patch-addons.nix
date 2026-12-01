# patchelf linux addons in node_modules, dropping musl packages it cannot fix
{
  lib,
  stdenv,
}:

lib.optionalString stdenv.hostPlatform.isLinux ''
  if [ -d node_modules ]; then
    find node_modules -type d -name '*musl*' -prune -exec rm -rf {} +
    autoPatchelf node_modules
  fi
''
