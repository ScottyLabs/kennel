kennelInputs: [
  (import ./core.nix kennelInputs)
  (import ./shell.nix kennelInputs)
  ./hooks.nix
  ./processes.nix
  ./kennel.nix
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
  (import ./postgres.nix kennelInputs)
  ./sqlite.nix
  ./valkey.nix
  (import ./garage.nix kennelInputs)
  (import ./ricochet.nix kennelInputs)
]
