# The servers themselves come from the shared registry, see options/nixvim/editors.nix.
{
  flake.modules.nixvim = {
    default = {
      plugins.lspconfig.enable = true;
      lsp = {
        inlayHints.enable = true;
        keymaps = [
          {
            key = "g.";
            mode = [
              "n"
              "x"
            ];
            lspBufAction = "code_action";
            options.desc = "Code action";
          }
        ];
      };
    };
    # json and yaml schemas for jsonls and yamlls
    extras.plugins.schemastore.enable = true;
  };
}
