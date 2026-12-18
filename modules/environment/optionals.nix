{ lib', ... }:
{
  flake.modules.homeManager.default =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      pythonWithPackages = pkgs.python3.withPackages (ps: with ps; [ typer ]);
      openUrl =
        if pkgs.stdenv.hostPlatform.isDarwin then
          "/usr/bin/open"
        else
          lib.getExe' pkgs.xdg-utils "xdg-open";
      # Responses are never stored, lack validators, and evict what earlier servers cached on the origin.
      previewConfig = lib'.mkCaddyfile {
        inherit pkgs;
        caddy = pkgs.caddy-custom;
        text = ''
          {
            admin off
            persist_config off
            log {
              level ERROR
            }
          }
          http://:{$PREVIEW_PORT} {
            bind {$PREVIEW_HOST}
            root * {$PREVIEW_ROOT}
            try_files {path} {path}/ {$PREVIEW_FALLBACK}
            file_server browse
            header {
              Cache-Control no-store
              Clear-Site-Data `"cache"`
              -ETag
              -Last-Modified
            }
          }
        '';
      };
    in
    lib.mkIf config.custom.features.extras.enable {
      home.shellAliases = {
        tdf = "${lib.getExe pkgs.tdf} --fullscreen";
      };
      programs = {
        gradle.enable = true;
        java.enable = true;
      };
      custom.bump = {
        buf = {
          lockfile = "buf.lock";
          commands = [
            [
              (lib.getExe pkgs.buf)
              "dep"
              "update"
            ]
          ];
        };
        # swift ships with xcode instead of nixpkgs
        swift = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
          lockfile = "Package.resolved";
          commands = [
            [
              "/usr/bin/swift"
              "package"
              "update"
            ]
          ];
        };
      };
      custom.commands.preview.text = /* bash */ ''
        # @describe Serve a directory or file for local previews without any caching
        # @option -H --host=localhost  Address to listen on, such as 0.0.0.0 to share it on the network
        # @option -p --port=8080       Port to listen on
        # @flag -o --open              Open the page in the browser
        # @flag -s --spa               Answer missing paths with the index or the given file
        # @arg path=dist/preview       Directory to serve, or a file to serve from its directory

        if [[ -d $argc_path ]]; then
          root="$argc_path"
          page=""
          index="index.html"
        elif [[ -f $argc_path ]]; then
          root="$(dirname "$argc_path")"
          page="$(basename "$argc_path")"
          index="$page"
        else
          echo "No such file or directory: $argc_path" >&2
          exit 1
        fi

        if [[ $argc_host == 0.0.0.0 || $argc_host == :: ]]; then
          url="http://localhost:$argc_port/$page"
        else
          url="http://$argc_host:$argc_port/$page"
        fi

        echo "Serving $url" >&2

        # Opens the page once caddy accepts connections.
        if [[ -n $argc_open ]]; then
          ${lib.getExe pkgs.curl} --silent --head --output /dev/null --retry 50 --retry-connrefused --retry-delay 0.1 "$url" && ${openUrl} "$url" &
        fi

        export PREVIEW_HOST="$argc_host" PREVIEW_PORT="$argc_port" PREVIEW_ROOT="$root" PREVIEW_FALLBACK="''${argc_spa:+/$index}"
        exec ${lib.getExe pkgs.caddy-custom} run --adapter caddyfile --config ${previewConfig}
      '';
      home.packages = with pkgs; [
        gomplate
        grpcui
        mqttui
        plantuml
        mu-repo
        cc2538-bsl
        comrak
        mdbook
        treefmt-nix
        llm
        janice
        touying
        mcp-proxy
        pdfpc
        pympress
        jsonfmt
        caddy-custom
        mailpit
        zapp
        todoist-cli
        harlequin
        usql
        flow-control
        google-lighthouse
        caligula
        gcc
        stress-ng
        ookla-speedtest
        # backup
        restic
        autorestic
        restic-browser
        # icloud
        icloudpd
        icloud-photos-sync
        # markdown
        html2markdown
        md-tui
        glow
        # pdf
        # tdf # used via alias
        pdf-cli
        # office
        officecli-bin
        # python
        pythonWithPackages
        pylyzer
        basedpyright
        zuban
        pyrefly-bin
        # mcp servers
        ast-grep-mcp
        # my own packages
        arguebuf
        makejinja
      ];
    };
}
