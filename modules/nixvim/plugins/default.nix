# Plugins that need little configuration, the others have a file of their own.
{
  flake.modules.nixvim = {
    default.plugins = {
      blink-pairs.enable = true;
      conflict = {
        enable = true;
        # The keys of git-conflict.nvim, its predecessor, since the default `cc` shadows the builtin.
        settings.default_mappings = {
          current = "co";
          incoming = "ct";
          none = "c0";
        };
      };
      flash.enable = true;
      gitignore.enable = true;
      gitsigns.enable = true;
      grug-far.enable = true;
      lualine = {
        enable = true;
        settings = {
          options.globalstatus = true;
          tabline = {
            lualine_a = [ "tabs" ];
            lualine_b = [ "buffers" ];
          };
        };
      };
      mini-icons = {
        enable = true;
        # Plugins that only know nvim-web-devicons, e.g. lualine, get mini.icons too.
        mockDevIcons = true;
      };
      nvim-lightbulb = {
        enable = true;
        settings.autocmd.enabled = true;
      };
      oil = {
        enable = true;
        settings = {
          default_file_explorer = false;
          delete_to_trash = true;
        };
      };
      persistence.enable = true;
      quicker.enable = true;
      wrapping = {
        enable = false;
        settings.softener.gitcommit = true;
      };
    };
    extras.plugins = {
      dap.enable = true;
      dap-python.enable = true;
      dap-view.enable = true;
      dap-virtual-text.enable = true;
    };
  };
}
