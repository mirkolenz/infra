# Local LLM inference server (oMLX) on macOS.
{
  flake.modules.darwin.default = {
    services.omlx = {
      enable = true;
      settings = {
        # only reachable from this machine, so the admin UI needs no key
        auth.skip_api_key_verification = true;
        cache.ssd_cache_max_size = "32GB"; # prompt states that survive restarts
        server.port = 18003;
      };
      # the quant of the oMLX author keeps the MTP head, with sampling defaults in its generation config
      models."qwen3.6-35b-a3b" = {
        repo = "Jundot/Qwen3.6-35B-A3B-oQ4e-mtp";
        settings = {
          # keep-sorted start
          max_context_window = 256 * 1024;
          mtp_enabled = true;
          # keep-sorted end
        };
      };
    };
  };
}
