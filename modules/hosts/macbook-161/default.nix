{
  inputs,
  config,
  ...
}:
let
  inherit (config.flake.modules) nixos;
in
{
  configurations.nixos.macbook-161 = {
    system = "x86_64-linux";
    module =
      {
        config,
        pkgs,
        ...
      }:
      {
        imports = [
          nixos.default
          nixos.apple-t2
          "${inputs.nixos-hardware}/common/pc/laptop"
          # Not `cpu-only`: the GPU half brings the VA-API and compute drivers
          # for the Intel graphics, which nothing else configures, and it sets
          # the same `i915.enable_guc=2` KaiT2en asks for.
          "${inputs.nixos-hardware}/common/cpu/intel/coffee-lake"
        ];

        # Business use, so only what the hardware needs to work. Everything
        # else upstream offers is an option of the module, see its files.
        custom.apple-t2 = {
          model = "MacBookPro16,1";
          user = config.custom.user.login;
          firmware.enable = true;
          graphics.mode = "hybrid";
          # USB and DisplayPort alternate mode work without it.
          thunderbolt.enable = false;
        };

        # The Intel GPU module loads i915 from the initrd, which would put a
        # display driver in front of `t2gmux` before it has assigned the panel.
        # Nothing in stage 1 needs a console that early.
        hardware.intelgpu.loadInInitrd = false;
        custom.features = {
          graphical.desktopManager = "gnome";
          extras.enable = true;
        };

        boot.binfmt.emulatedSystems = [ "aarch64-linux" ];
        boot.loader.systemd-boot = {
          enable = true;
          configurationLimit = 3;
        };

        environment.systemPackages = [ pkgs.brightnessctl ];
      };
  };
}
