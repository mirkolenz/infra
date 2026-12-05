# Local LLM inference server (llama.cpp) on macOS, replaced by oMLX.
{
  flake.modules.darwin.default = {
    services.llama-cpp = {
      enable = false;
      # https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md
      presets = {
        "*" = {
          # keep-sorted start
          agent = true;
          cache-ram = 8 * 1024; # MiB, prompt states kept when switching between sessions
          cache-type-k = "q8_0";
          cache-type-v = "q8_0";
          ctx-size = 256 * 1024; # shared by all slots
          dedup-cache-models = true;
          fit = "off";
          flash-attn = "on";
          kv-unified = true;
          load-mode = "mlock";
          n-gpu-layers = "all";
          parallel = 4;
          reasoning-preserve = true;
          sleep-idle-seconds = -1;
          spec-draft-type-k = "q8_0";
          spec-draft-type-v = "q8_0";
          tools = true;
          # keep-sorted end
        };
        # https://unsloth.ai/docs/models/qwen4#recommended-qwen4-settings
        # every quant embeds the MTP head
        "qwen4-35b-a3b" = {
          # keep-sorted start
          hf-repo = "unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_XL";
          # reads the n-gram table from SSD on demand instead of locking it in memory
          lazy-mode = "on";
          load-mode = "mmap";
          min-p = 0.0;
          override-tensor = "per_layer_token_embd=CPU";
          spec-draft-n-max = 2;
          # ngram-mod drafts repeated text for free and has priority, MTP is the fallback
          spec-type = "ngram-mod,draft-mtp";
          temperature = 1.0;
          top-k = 20;
          top-p = 0.95;
          # keep-sorted end
        };
      };
      settings = {
        # keep-sorted start
        models-max = 1;
        no-models-autoload = true;
        port = 18000;
        # keep-sorted end
      };
    };
  };
}
