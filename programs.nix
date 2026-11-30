{ pkgs, ... }:

{
  imports = [ ./nodejs/nodejs.nix ];

  programs.fzf.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    enableBashIntegration = true;
  };

  home.packages = with pkgs; [
    curl
    fd
    gh
    gnumake
    gnupg
    python315
    ripgrep
  ];
}
