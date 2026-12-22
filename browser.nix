{ config, lib, pkgs, zen-browser, ... }:

let
  firefoxMcpServer = pkgs.buildNpmPackage rec {
    pname = "firefox-mcp";
    version = "0.11.2";
    src = pkgs.fetchFromGitHub {
      owner = "mozilla";
      repo = "firefox-mcp";
      tag = "v${version}";
      hash = "sha256-47ZWiY9mB+KhP2gpR94yHrey/zm0boXwbN+wuxHtdds=";
    };
    npmDepsHash = "sha256-eEsatjsovS77l00qdDsW/SmL0+MDEBE5dA0PoqsHTvE=";
    npmFlags = [ "--ignore-scripts" ];
    meta.mainProgram = "firefox-mcp";
  };

  firefoxMcp = pkgs.writeShellApplication {
    name = "firefox-mcp";
    runtimeInputs = [ pkgs.geckodriver pkgs.coreutils pkgs.procps ];
    text = ''
      profile=$(mktemp -d "''${XDG_RUNTIME_DIR:-/tmp}/firefox-mcp.XXXXXX")

      ${lib.getExe firefoxMcpServer} \
        --firefox-path ${pkgs.firefox}/bin/.firefox-wrapped \
        --profile-path "$profile" \
        --headless \
        "$@" <&0 &
      server=$!
      trap 'kill -TERM "$server" 2>/dev/null || true' TERM INT HUP
      status=0
      wait "$server" || status=$?
      while kill -0 "$server" 2>/dev/null; do
        wait "$server" || status=$?
      done

      mapfile -t browsers < <(pgrep -f -- "--profile $profile/" || true)
      if (( ''${#browsers[@]} )); then
        kill -TERM "''${browsers[@]}" 2>/dev/null || true
        for _ in $(seq 50); do
          kill -0 "''${browsers[@]}" 2>/dev/null || break
          sleep 0.1
        done
        kill -KILL "''${browsers[@]}" 2>/dev/null || true
      fi
      rm -rf "$profile"
      exit "$status"
    '';
  };

  mcpConfig = pkgs.writeText "firefox-mcp.json" (builtins.toJSON {
    command = lib.getExe firefoxMcp;
    exposure = "deferred";
    description = "Browse the web in a headless Firefox with a fresh profile each session: open pages, read and fill them, take screenshots, and inspect console and network.";
  });

  setupMcp = pkgs.writeShellApplication {
    name = "firefox-setup-mcp";
    runtimeInputs = [ pkgs.coreutils pkgs.jq ];
    text = ''
      config=${lib.escapeShellArg "${config.home.homeDirectory}/.pi/agent/mcp.json"}
      mkdir -p "$(dirname "$config")"
      tmp=$(mktemp "$(dirname "$config")/.mcp.json.XXXXXX")
      trap 'rm -f "$tmp"' EXIT
      if [[ -e "$config" ]]; then
        jq --slurpfile firefox ${mcpConfig} '.mcpServers.firefox = $firefox[0]' "$config" > "$tmp"
      else
        jq -n --slurpfile firefox ${mcpConfig} '{mcpServers: {firefox: $firefox[0]}}' > "$tmp"
      fi
      mv "$tmp" "$config"
    '';
  };
in {
  imports = [ zen-browser.homeModules.beta ];

  programs.zen-browser.enable = true;
  programs.zen-browser.policies.ExtensionSettings."{ef87d84c-2127-493f-b952-5b4e744245bc}" = {
    install_url = "https://addons.mozilla.org/firefox/downloads/latest/aw-watcher-web/latest.xpi";
    installation_mode = "force_installed";
  };
  home.sessionVariables.SCREEN_TIME_BROWSER_APPS = "zen-beta";

  home.packages = [ pkgs.firefox pkgs.brave firefoxMcp ];

  home.activation.firefoxMcp = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${setupMcp}/bin/firefox-setup-mcp
  '';
}
