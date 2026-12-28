# Tern

`applications.nix` installs [Tern](https://stencil.so/tern) on x86_64 Linux from its latest stable release.

Tern cannot update itself from the Nix store. To move to a new release, run `nix flake update tern-release`, then `make home`.
