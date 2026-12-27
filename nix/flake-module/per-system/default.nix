kennelInputs: [
  (import ./core.nix kennelInputs)
  (import ./shell.nix kennelInputs)
  (import ./hooks.nix kennelInputs)
  ./processes.nix
  ./kennel.nix
  ./docs.nix
  ./checks.nix
  ./conventions
  ./secrets.nix
  ./ci.nix
  ./security.nix
  (import ./rust kennelInputs)
  (import ./javascript kennelInputs)
  ./deno
  (import ./node kennelInputs)
  (import ./python.nix kennelInputs)
  (import ./android.nix kennelInputs)
  (import ./ios.nix kennelInputs)
  ./postgres.nix
  ./sqlite.nix
  ./valkey.nix
  ./garage.nix
  (import ./ricochet.nix kennelInputs)
]
