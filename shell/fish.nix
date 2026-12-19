{ ... }:

{
  programs.fish = {
    enable = true;
    shellAliases.cd = "z";
  };

  programs.fzf = {
    enableFishIntegration = true;
    fileWidgetOptions = [ "--walker-skip=.git,node_modules,.venv,.svelte-kit,.vercel,.direnv" ];
  };
  programs.direnv.enableFishIntegration = true;

  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
    enableBashIntegration = false;
    enableZshIntegration = false;
  };

}
