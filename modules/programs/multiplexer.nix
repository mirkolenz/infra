# Commands that herdr and Rex both bind, so either one is a full frontend to them.
{
  flake.modules.homeManager.default =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      # Repositories are checked out as <owner>/<repo>, putting `.git` three levels below each root.
      listRoot = root: ''
        fd --base-directory ${lib.escapeShellArg root} --hidden --no-ignore --type d --max-depth 3 --glob .git \
          --format ${lib.escapeShellArg "${root}/{//}\t${baseNameOf root}/{//}"}
      '';
    in
    {
      custom.commands = {
        # The label keeps the root, so private projects stand out.
        list-projects = {
          runtimeInputs = [ pkgs.fd ];
          text = ''
            # @describe List the repositories of the project roots as tab-separated path and label

            ${listRoot config.xdg.userDirs.projects}
            ${listRoot config.custom.privateProjects}
          '';
        };
        prompt-editor = {
          runtimeInputs = [
            pkgs.coreutils
            config.programs.micro.package
          ];
          text = ''
            # @describe Draft a prompt in an editor and send it to the agent of a pane
            # @arg send~ <CMD>  Command that sends the prompt given as its last argument

            draft="$(mktemp --suffix .md)"
            trap 'rm -f -- "$draft"' EXIT

            micro "$draft"
            prompt="$(<"$draft")"

            [[ -n "''${prompt//[[:space:]]/}" ]] || exit 0

            if ! "''${argc_send[@]}" "$prompt"; then
              read -rp "Sending failed, press enter to discard the draft."
              exit 1
            fi
          '';
        };
      };
    };
}
