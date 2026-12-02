# Local LLM inference server (Splash) on macOS, an alternative to mlx-serve.
{
  flake.modules.darwin.default = {
    services.splash = {
      enable = false;
      # https://github.com/incoai/splash#models
      instances."qwen3.8-27b" = {
        # keep-sorted start
        announce-served-name = true;
        max-context = 256 * 1024;
        model = "unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M";
        port = 18002;
        # keep-sorted end
      };
    };
  };
}
