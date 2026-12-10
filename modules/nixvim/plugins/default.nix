{
  flake.modules.nixvim.default = {
    plugins = {
      blink-pairs.enable = true;
      flash.enable = true;
      conflict = {
        enable = true;
        # The keys of git-conflict.nvim, its predecessor, since the default `cc` shadows the builtin.
        settings.default_mappings = {
          current = "co";
          incoming = "ct";
          none = "c0";
        };
      };
      gitignore.enable = true;
      gitsigns.enable = true;
      grug-far.enable = true;
      mini-icons = {
        enable = true;
        # Plugins that only know nvim-web-devicons, e.g. lualine, get mini.icons too.
        mockDevIcons = true;
      };
      persistence.enable = true;
      quicker.enable = true;
    };
  };
}
