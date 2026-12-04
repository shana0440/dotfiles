{ config, lib, pkgs, inputs, ... }:

let
  mei = import ./package.nix { inherit pkgs; src = inputs.mei; };
  mcpConfig = pkgs.writeText "mei-mcp.json" (builtins.toJSON {
    command = "${mei}/bin/mei-mcp";
    env.MEI_HOME = "${config.xdg.dataHome}/mei";
    enabled = true;
    exposure = "deferred";
    description = "Manage mei's task board, workers, background tasks and schedules.";
  });
  setupMcp = pkgs.writeShellApplication {
    name = "mei-setup-mcp";
    runtimeInputs = [ pkgs.coreutils pkgs.jq ];
    text = ''
      config=${lib.escapeShellArg "${config.home.homeDirectory}/.pi/agent/mcp.json"}
      mkdir -p "$(dirname "$config")"
      tmp=$(mktemp "$(dirname "$config")/.mcp.json.XXXXXX")
      trap 'rm -f "$tmp"' EXIT
      if [[ -e "$config" ]]; then
        jq --slurpfile mei ${mcpConfig} '.mcpServers.mei = $mei[0]' "$config" > "$tmp"
      else
        jq -n --slurpfile mei ${mcpConfig} '{mcpServers: {mei: $mei[0]}}' > "$tmp"
      fi
      mv "$tmp" "$config"
    '';
  };
  seedHome = pkgs.writeShellApplication {
    name = "mei-seed-home";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      home="''${MEI_HOME:-$HOME/.local/share/mei}"
      mkdir -p "$home"
      cp -r --no-preserve=mode --update=none ${mei}/lib/mei/template/. "$home"
    '';
  };
in
{
  home.packages = [ mei ];

  home.activation.meiMcp = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${setupMcp}/bin/mei-setup-mcp
  '';

  xdg.dataFile."mei/.agents/skills/desktop".source = config.lib.file.mkOutOfStoreSymlink
    "${config.dotfiles.directory}/mei/skills/desktop";

  systemd.user.services.mei = {
    Unit.Description = "mei personal assistant daemon";
    Service = {
      ExecStartPre = "${seedHome}/bin/mei-seed-home";
      ExecStart = "${mei}/bin/mei-daemon";
      Environment = "PATH=${config.home.homeDirectory}/.local/bin:${config.home.profileDirectory}/bin:/run/wrappers/bin:/run/current-system/sw/bin";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
