{ pkgs, inputs, ... }:

{
  home.packages = [ (import ./package.nix { inherit pkgs inputs; }) ];
}
