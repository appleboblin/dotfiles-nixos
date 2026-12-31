{ config, pkgs, ... }:
# Local models behind one OpenAI-compatible address, 127.0.0.1:8090, for Hermes and
# anything else. A request names the model, llama-swap starts it and unloads the one
# that was loaded, and each model unloads after 15 minutes idle. llama-swap itself
# holds no video memory. The model files live in ~/models (see its README).
let
  models = "${config.home.homeDirectory}/models";

  # 64k context is the least Hermes accepts, and --jinja turns on tool calls.
  # -np 1: one slot gets the whole 64k. With the default 4 slots sharing it, two
  # Hermes requests at once overflowed it and llama-server cut a reply off.
  server = file: extra: ''
    ${pkgs.llama-cpp-rocm}/bin/llama-server --port ''${PORT} -m ${file}
    --jinja -c 65536 -ngl 99 -np 1 ${extra}
  '';
  # Qwen4's n-gram table stays in RAM, which is what lets it fit in 24 GB
  qwen4Flags = "-ot per_layer_token_embd.weight=CPU";
  qwen4 = file: server file qwen4Flags;
  # Measured 2026-12-29 on IQ4_XS at 64k: MTP (the model's own draft layer) took output
  # from 77 to 127 tok/s on code and 76 to 99 on prose, for 0.9 GB. -ub 1024 read a 35k
  # prompt in 14 s instead of 18.5. -ub 2048 was no faster and took 73 s on its first
  # long prompt after loading. Not on official/uncensored: they're already at 25.3 GB.
  fast = "--spec-type draft-mtp --spec-draft-n-max 2 -ub 1024";
  # --no-mmproj-offload: the vision file and its image work stay in RAM, which frees
  # about 1 GB of VRAM. Images still work, just encoded on the CPU, more slowly.

  settings = {
    healthCheckTimeout = 300; # loading takes about a minute
    models = {
      qwen4-unsloth = {
        name = "Qwen4 35B-A3B (Unsloth UD-IQ4_XS)";
        # Sees images. With a 4000x3000 photo it peaked at 25.46 of 25.75 GB
        cmd = server "${models}/unsloth-qwen4/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf" "${qwen4Flags} --mmproj ${models}/unsloth-qwen4/mmproj-BF16.gguf --no-mmproj-offload ${fast}";
        ttl = 900;
      };
      # Unsloth Dynamic v3.5 (Dec 28), on trial against qwen4-unsloth: their UD-IQ4_XS
      # had no v3.5 build yet. 1.2 GB smaller; part 2 is a hard link to the same file.
      qwen4-q3kxl = {
        name = "Qwen4 35B-A3B (Unsloth UD-Q3_K_XL, Dynamic v3.5)";
        cmd = server "${models}/unsloth-qwen4-v3.5-q3kxl/Qwen4-35B-A3B-UD-Q3_K_XL-00001-of-00002.gguf" "${qwen4Flags} --mmproj ${models}/unsloth-qwen4-v3.5-q3kxl/mmproj-BF16.gguf --no-mmproj-offload";
        ttl = 900;
      };
      # No room left for images at 64k context, here or in qwen4-uncensored
      qwen4-official = {
        name = "Qwen4 35B-A3B (official Q4_K_M)";
        cmd = qwen4 "${models}/qwen4-official/qwen4-35b-a3b-q4_K_M.gguf";
        ttl = 900;
      };
      qwen4-uncensored = {
        name = "Qwen4 35B-A3B uncensored (AtomicChat AD-IQ4_XS)";
        cmd = qwen4 "${models}/atomicchat-qwen4-uncensored/Qwen4-35B-A3B-Uncensored-AD-IQ4_XS-00001-of-00002.gguf";
        ttl = 900;
      };
      # The same model the Pi uses through the system Ollama, but Unsloth's copy:
      # that Ollama's store is private to its service.
      "qwen3.8-unsloth" = {
        name = "Qwen3.8 27B (Unsloth UD-Q4_K_XL)";
        # Sees images. With a 4000x3000 photo it peaked at 25.57 of 25.75 GB
        cmd = server "${models}/unsloth-qwen3.8/Qwen3.8-27B-UD-Q4_K_XL.gguf" "--mmproj ${models}/unsloth-qwen3.8/mmproj-BF16.gguf";
        ttl = 900;
      };
      # Mistral's coding model. Its context takes about 10 GB at 64k, so it's kept at
      # 8 bits; that and its vision file peaked at 23.0 of 25.75 GB.
      devstral-small-2 = {
        name = "Devstral Small 2 24B (Unsloth UD-Q4_K_XL)";
        cmd = server "${models}/unsloth-devstral-small-2/Devstral-Small-2-24B-Instruct-2512-UD-Q4_K_XL.gguf" "-fa on -ctk q8_0 -ctv q8_0 --mmproj ${models}/unsloth-devstral-small-2/mmproj-BF16.gguf";
        ttl = 900;
      };
    };
  };
  configFile = (pkgs.formats.yaml { }).generate "llama-swap.yaml" settings;
in
{
  home.packages = [ pkgs.llama-swap ];

  systemd.user.services.llama-swap = {
    Unit = {
      Description = "llama-swap: local models on 127.0.0.1:8090";
      After = [ "default.target" ];
    };
    Install.WantedBy = [ "default.target" ];
    Service = {
      Environment = [
        # only the 7900 XTX, never the iGPU
        "HIP_VISIBLE_DEVICES=0"
        "ROCR_VISIBLE_DEVICES=0"
      ];
      ExecStart = "${pkgs.llama-swap}/bin/llama-swap -config ${configFile} -listen 127.0.0.1:8090";
      Restart = "on-failure";
      RestartSec = 5; # the old qwen4 socket may still hold 8090 for a moment during a switch
    };
  };
}
