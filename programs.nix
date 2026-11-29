{ lib, pkgs, ... }:

{
  programs.fzf.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    enableBashIntegration = true;
  };

  home.shellAliases.docker = "podman";

  xdg.configFile."systemd/user/sockets.target.wants/podman.socket" =
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      source = "${pkgs.podman}/share/systemd/user/podman.socket";
    };

  home.packages = with pkgs; [
    nodejs
    curl
    fd
    gh
    gnumake
    gnupg
    podman
    podman-compose
    python315
    ripgrep
  ];
}
