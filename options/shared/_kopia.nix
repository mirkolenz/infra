# `services.kopia` for NixOS and nix-darwin, whose modules run the generated scripts.
# The repository connection lives in the state directory, without persisting the password.
# It is renewed whenever the connection arguments change, and the policies are imported on every start.
# The server runs the web UI, along with the scheduler of the sources added there and the maintenance.
# The leading underscore hides this declaration from import-tree.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.kopia;
  op = config.services.onepassword-secrets;
  item = "op://NixOS/${cfg.onepassword.item}";
  inherit (config.networking) hostName;
  inherit (lib) types;
  jsonFormat = pkgs.formats.json { };
  kopia = lib.getExe cfg.package;
  toArgs = lib.cli.toCommandLineGNU { };

  settingsType = types.attrsOf (
    types.nullOr (
      types.oneOf [
        types.bool
        types.int
        types.str
        (types.listOf types.str)
      ]
    )
  );

  credentialFilesType = types.addCheck (types.attrsOf types.externalPath) (
    files: lib.all lib.strings.isValidPosixName (lib.attrNames files)
  );

  # Keep the assignment separate from export so a failed read stops the script.
  loadCredentials = lib.concatMapAttrsStringSep "\n" (
    name: path: ''
      if [[ -v CREDENTIALS_DIRECTORY ]]; then
        ${name}=$(< "$CREDENTIALS_DIRECTORY/${name}")
      else
        ${name}=$(< ${lib.escapeShellArg path})
      fi

      export ${name}
    ''
  );

  mkEnvironment = repo: ''
    set -euo pipefail
    set -a
    ${lib.toShellVars {
      KOPIA_CONFIG_PATH = "${repo.dirs.state}/repository.config";
      KOPIA_CACHE_DIRECTORY = repo.dirs.cache;
      KOPIA_LOG_DIR = repo.dirs.log;
      KOPIA_CHECK_FOR_UPDATES = "false";
      KOPIA_PERSIST_CREDENTIALS_ON_CONNECT = "false";
    }}
    set +a

    ${loadCredentials repo.credentials}
  '';

  # Serialized by a lock, since the jobs of a repository share its connection,
  # and released before the job runs, since the server holds on to its descriptors.
  mkConnect =
    name: repo:
    let
      args = lib.escapeShellArgs ([ repo.backend ] ++ toArgs repo.settings);
    in
    ''
      stamp=${lib.escapeShellArg "${repo.dirs.state}/connection"}
      hash=${lib.hashString "sha256" args}

      {
        ${lib.getExe' pkgs.flock "flock"} 9

        if [[ ! -f $KOPIA_CONFIG_PATH || ! -f $stamp || $(< "$stamp") != "$hash" ]]; then
          if [[ -f $KOPIA_CONFIG_PATH ]]; then
            ${kopia} repository disconnect
          fi

          ${kopia} repository connect ${args}${lib.optionalString repo.initialize " || ${kopia} repository create ${args}"}
          echo "$hash" > "$stamp"
        fi

        ${lib.optionalString (repo.policies != { } || repo.deleteOtherPolicies) ''
          ${kopia} policy import --from-file=${jsonFormat.generate "kopia-${name}-policies.json" repo.policies}${lib.optionalString repo.deleteOtherPolicies " --delete-other-policies"}
        ''}
      } 9> ${lib.escapeShellArg "${repo.dirs.state}/lock"}
    '';

  repositoryModule =
    { name, config, ... }:
    let
      environment = mkEnvironment config;
      connect = mkConnect name config;
      mkJob = job: extraCredentials: text: {
        credentials = config.credentials // extraCredentials;
        script = pkgs.writeShellScript "kopia-${name}-${job}" ''
          ${environment}
          ${connect}
          ${loadCredentials extraCredentials}
          ${text}
        '';
      };
    in
    {
      options = {
        user = lib.mkOption {
          type = types.str;
          default = "root";
          description = "The user that runs the backups and the server.";
        };

        backend = lib.mkOption {
          type = types.str;
          example = "s3";
          description = "The storage backend, a subcommand of `kopia repository connect`.";
        };

        settings = lib.mkOption {
          type = settingsType;
          default = { };
          example = {
            bucket = "backups";
            endpoint = "s3.eu-central-1.wasabisys.com";
            prefix = "macbook/";
          };
          description = ''
            Flags of `kopia repository connect <backend>`, covering the backend and the connection.
            Changing these flags reconnects the repository.
            Use {option}`credentials` for secrets such as `AWS_SECRET_ACCESS_KEY`.
          '';
        };

        onepassword.enable = lib.mkEnableOption "the repository password and S3 credentials in services.kopia.onepassword.item";

        passwordFile = lib.mkOption {
          type = types.externalPath;
          description = "File containing the repository password.";
        };

        credentials = lib.mkOption {
          type = credentialFilesType;
          default = { };
          example.AWS_SECRET_ACCESS_KEY = "/etc/credstore/kopia.aws-secret";
          description = ''
            Files containing backend credentials, keyed by environment variable name.
            NixOS jobs use systemd credentials. The wrapper and launchd read the files directly.
          '';
        };

        initialize = lib.mkOption {
          type = types.bool;
          default = false;
          description = "Whether to create the repository if connecting to it fails.";
        };

        paths = lib.mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = "Paths to snapshot on schedule, none disables the scheduled backup.";
        };

        policies = lib.mkOption {
          inherit (jsonFormat) type;
          default = { };
          example = {
            "(global)" = {
              retention = {
                keepDaily = 7;
                keepWeekly = 4;
                keepMonthly = 12;
                keepAnnual = 3;
              };
              files.ignore = [
                ".cache"
                "node_modules"
              ];
            };
          };
          description = ''
            Policies imported before every backup and server start, keyed by target like `(global)` or `user@host:/path`.
            A `scheduling` policy makes the server snapshot the path as well.
            See `kopia policy export` for the format.
          '';
        };

        deleteOtherPolicies = lib.mkOption {
          type = types.bool;
          default = false;
          description = ''
            Whether to delete the policies missing from {option}`policies`.
            This includes the sources added in the web UI, which then lose their schedule.
          '';
        };

        server = {
          enable = lib.mkEnableOption ''
            the Kopia server with its web UI.
            Sources added there are snapshotted by the server according to their `scheduling` policy
          '';

          passwordFile = lib.mkOption {
            type = types.externalPath;
            description = "File containing the password of the web UI.";
          };

          settings = lib.mkOption {
            type = types.submodule {
              freeformType = settingsType;
              options.insecure = lib.mkEnableOption "serving the Kopia web UI without TLS";
              options.address = lib.mkOption {
                type = types.str;
                default = "http://127.0.0.1:51515";
                description = "The address the server listens on.";
              };
            };
            default = { };
            example.server-username = "admin";
            description = "Flags of `kopia server start`. Configure TLS or explicitly enable insecure mode.";
          };
        };

        directory = lib.mkOption {
          type = types.str;
          internal = true;
          readOnly = true;
          default = "kopia/${name}";
          description = "The name of the state, cache and log directories.";
        };

        dirs = lib.mkOption {
          type = types.attrsOf types.str;
          internal = true;
          readOnly = true;
          default = lib.mapAttrs (_: root: "${root}/${config.directory}") {
            state = "/var/lib";
            cache = "/var/cache";
            log = "/var/log";
          };
        };

        jobs = lib.mkOption {
          type = types.attrsOf (
            types.submodule {
              options = {
                script = lib.mkOption { type = types.package; };
                credentials = lib.mkOption { type = credentialFilesType; };
              };
            }
          );
          internal = true;
          readOnly = true;
          description = "The scripts and credential files of the enabled jobs.";
        };

        wrapper = lib.mkOption {
          type = types.package;
          internal = true;
          readOnly = true;
        };
      };

      config = {
        # stable across network changes, unlike the hostname of macOS
        settings.override-hostname = lib.mkDefault hostName;
        passwordFile = lib.mkIf config.onepassword.enable op.secretPaths.kopiaPassword;
        credentials = lib.mkMerge [
          { KOPIA_PASSWORD = config.passwordFile; }
          (lib.mkIf config.onepassword.enable {
            AWS_ACCESS_KEY_ID = op.secretPaths.kopiaAccessKeyId;
            AWS_SECRET_ACCESS_KEY = op.secretPaths.kopiaSecretAccessKey;
          })
        ];

        jobs =
          lib.optionalAttrs (config.paths != [ ]) {
            backup = mkJob "backup" { } (
              lib.escapeShellArgs (
                cfg.sleepInhibitor
                ++ [
                  kopia
                  "snapshot"
                  "create"
                ]
                ++ config.paths
              )
            );
          }
          // lib.optionalAttrs config.server.enable {
            server = mkJob "server" { KOPIA_SERVER_PASSWORD = config.server.passwordFile; } ''
              exec ${kopia} server start ${lib.escapeShellArgs (toArgs config.server.settings)}
            '';
          };

        wrapper = pkgs.writeShellScriptBin "kopia-${name}" ''
          # A calling service may have unrelated credentials.
          unset CREDENTIALS_DIRECTORY
          ${environment}
          exec ${kopia} "$@"
        '';
      };
    };
in
{
  meta.maintainers = with lib.maintainers; [ mirkolenz ];

  options.services.kopia = {
    package = lib.mkPackageOption pkgs "kopia" { };

    onepassword.item = lib.mkOption {
      type = types.nonEmptyStr;
      description = "Item in the NixOS vault containing the shared repository password and S3 credentials.";
    };

    sleepInhibitor = lib.mkOption {
      type = types.listOf types.str;
      internal = true;
      description = "Command prefix that keeps the system awake during a backup, set by the platform module.";
    };

    repositories = lib.mkOption {
      type = types.attrsOf (types.submodule repositoryModule);
      default = { };
      description = "Kopia repositories, each with scheduled backups of its paths and an optional server.";
    };
  };

  config = {
    assertions = lib.mapAttrsToList (name: repo: {
      assertion = repo.backend == "filesystem" -> repo.settings ? path;
      message = "services.kopia.repositories.${name}: the filesystem backend requires settings.path.";
    }) cfg.repositories;

    environment.systemPackages = lib.mapAttrsToList (_: repo: repo.wrapper) cfg.repositories;

    services.onepassword-secrets.secrets =
      lib.mkIf (lib.any (repo: repo.onepassword.enable) (lib.attrValues cfg.repositories))
        {
          kopiaPassword.reference = "${item}/credential";
          kopiaAccessKeyId.reference = "${item}/access-key-id";
          kopiaSecretAccessKey.reference = "${item}/secret-access-key";
        };
  };
}
