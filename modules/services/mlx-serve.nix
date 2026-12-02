# Local LLM inference server (mlx-serve) on macOS.
{
  flake.modules.darwin.default = {
    services.mlx-serve = {
      enable = true;
      settings = {
        # keep-sorted start
        no-plugins = true;
        port = 18001;
        prefix-cache-disk = "32GB"; # prompt states that survive restarts
        # keep-sorted end
      };
      # https://github.com/ddalcu/mlx-serve/blob/main/docs/models.md
      # The pack of the mlx-serve author keeps the MTP head that common MLX conversions drop.
      models."qwen3.6-35b-a3b" = {
        repo = "ddalcu/Qwen3.6-35B-A3B-MLX-Serve-4bit";
        settings.ctx_size = 256 * 1024;
      };
    };
  };
}
