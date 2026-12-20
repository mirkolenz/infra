# The `unit-security` command of the `my-harden` skill.
{
  flake.modules.homeManager.default =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    lib.mkIf config.programs.agents.enable {
      programs.agents.sandbox.commands.allow = [ "unit-security" ];
      # nix stays the one of the host, which talks to its daemon
      custom.commands.unit-security = {
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
        ];
        text = /* bash */ ''
          # @describe Score the systemd hardening of NixOS hosts and tests in any flake, and profile units with shh
          # @meta inherit-flag-options
          # @option -f --flake  Flake reference, the current directory by default
          # @option -n --node   Node of the test that runs the units, needed only if the test has more nodes

          # Builds an attribute of `_unit-security.nix`, which takes the arguments as one JSON string.
          # Inherited options have their defaults here, since argc 1.25 rejects them after the subcommand otherwise.
          # Absent options become null.
          build() {
            local flake=''${argc_flake:-.} args

            # getFlake takes a local flake only by its absolute path
            if [[ -e $flake ]]; then
              flake=$(realpath "$flake")
            fi

            args=$(jq -nc --arg flake "$flake" --arg target "$argc_target" --arg node "''${argc_node-}" \
              --arg profile "''${argc_profile-}" --arg mode "''${argc_mode-}" \
              'def opt: if . == "" then null end;
              {$flake, $target, path: ($target | split(".")), node: ($node | opt), profile: ($profile | opt), mode: ($mode | opt), units: $ARGS.positional}' \
              --args "''${argc_units[@]}")
            nix build --impure --no-link --print-out-paths --file ${./_unit-security.nix} --argstr args "$args" "$1"
          }

          # @cmd Score units offline with systemd-analyze security
          # @arg target!  Host in nixosConfigurations, or the attribute path of a NixOS test
          # @arg units*   Units to score, every enabled service by default
          # @option -p --profile[default|nonetwork|strict|trusted]  Score as if the portable profile of systemd applied
          score() {
            local out
            out=$(build score)
            tail --quiet --lines=1 "$out"/*.service
            echo "$out"
          }

          # @cmd Profile units with shh during the script of a NixOS test, and print the options it suggests
          # @arg target!  Attribute path of a NixOS test
          # @arg units+   Units to profile
          # @option -m --mode[=standard|generic|aggressive]  Profiling mode of shh
          shh() {
            tail --verbose --lines=+1 "$(build shh)"/*.service.conf
          }
        '';
      };
    };
}
