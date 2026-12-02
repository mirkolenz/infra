{
  flake.modules.homeManager.default =
    { pkgs, ... }:
    {
      programs.ty = {
        enable = true;
        package = pkgs.ty-bin;
        # https://docs.astral.sh/ty/reference/configuration/
        settings = {
          terminal.output-format = "concise";
          analysis.return-type-inference = "always";
          # Preview, gives each PEP 723 script its own uv environment.
          project-manager.script = "uv";
        };
      };
    };
}
