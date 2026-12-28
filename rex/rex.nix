{ inputs, lib, ... }:

{
  imports = [ inputs.rex.homeManagerModules.default ];

  services.rex.enable = true;
  services.rex.tailscale.enable = true;
  programs.rex.sshGuard = false;

  systemd.user.services.rex = {
    Unit.After = [ "hyprland-clients.target" ];
    Install.WantedBy = lib.mkForce [ "hyprland-clients.target" ];
  };
}
