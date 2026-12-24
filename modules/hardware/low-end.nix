# Hosts with little memory or a weak CPU, where unbounded builds and evaluations
# drove the system into systemd-oomd kills.
{
  flake.modules.nixos.low-end = {
    nix.settings = {
      max-jobs = 2;
      eval-cores = 1;
      max-substitution-jobs = 4;
    };

    # Cheaper on the CPU than zstd.
    boot.zswap.compressor = "lz4";
  };
}
