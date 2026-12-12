{
  flake.modules.homeManager.default =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    lib.mkIf config.custom.features.extras.enable {
      programs.bun = {
        enable = true;
        # https://bun.com/docs/runtime/bunfig
        settings.install.minimumReleaseAge = config.custom.minReleaseAge.npm * 24 * 60 * 60; # seconds
      };
      programs.npm = {
        enable = true;
        # https://blog.npmjs.org/post/141702881055/package-install-scripts-vulnerability
        # https://docs.npmjs.com/cli/v11/using-npm/config
        settings = {
          prefix = "\${HOME}/.npm";
          ignore-scripts = true;
          min-release-age = config.custom.minReleaseAge.npm; # days
          allow-directory = "root";
          allow-file = "root";
          allow-git = "root";
          allow-remote = "root";
        };
      };
      home.packages = with pkgs; [
        svgo
        tsgolint
        shadcn
        mcp-inspector
        cf
      ];
      custom.bump.npm = {
        lockfile = "package-lock.json";
        ranges = "node";
        commands = [
          [
            (lib.getExe' config.programs.npm.package "npm")
            "update"
          ]
        ];
      };
      custom.bump.bun = {
        lockfile = "bun.lock";
        ranges = "node";
        commands = [
          [
            (lib.getExe config.programs.bun.package)
            "update"
            "--recursive"
          ]
        ];
      };
    };
}
