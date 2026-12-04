{ config, lib, pkgs, ... }:

let
  theme = pkgs.fetchurl {
    url = "https://github.com/Xtenso/qbittorrent-theme/releases/download/v2026.11.28.4/Nightseed.qbtheme";
    hash = "sha256-MNDw84B6lzgL/Ah59Ckumr/ad445MzXUm0e367Uw9XE=";
  };
  setup = "${pkgs.python3}/bin/python3 ${./bittorrent/configure.py} ${theme}";
in {
  home.packages = [
    (pkgs.symlinkJoin {
      name = "qbittorrent-nightseed";
      paths = [ pkgs.qbittorrent ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/qbittorrent --run ${lib.escapeShellArg setup}
      '';
      inherit (pkgs.qbittorrent) meta;
    })
    (pkgs.writeShellApplication {
      name = "torrent";
      text = ''
        exec ${pkgs.python3}/bin/python3 ${./bittorrent/torrent.py} "$@"
      '';
    })
  ];

  xdg.dataFile."qBittorrent/Nightseed.qbtheme".source = theme;

  home.activation.qbittorrentSetup = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run env XDG_CONFIG_HOME=${lib.escapeShellArg config.xdg.configHome} \
      ${setup}
  '';
}
