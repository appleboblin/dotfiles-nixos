{
  inputs,
  lib,
  pkgs,
  ...
}:
# Hermes Agent (Nous Research) on the local models that llama-swap.nix serves.
# Settings below are merged into ~/.hermes/config.yaml on every switch. Since Nix
# manages the config, `hermes config set` refuses all changes: edit this file instead.
let
  listen = "127.0.0.1:8090"; # llama-swap, see llama-swap.nix
  qwen4Efforts = [
    "low"
    "high"
    "xhigh"
  ];
in
{
  imports = [ inputs.hermes-agent.homeManagerModules.default ];

  programs.hermes-agent = {
    enable = true; # the `hermes` command
    desktop.enable = true; # the Electron app: `hermes-desktop`, or "Hermes" in the launcher
  };

  services.hermes-agent = {
    enable = true; # writes the config only: no messaging gateway, no login service
    settings = {
      model = {
        provider = "custom";
        base_url = "http://${listen}/v1";
        default = "qwen4-unsloth"; # one of the models in llama-swap.nix; /model switches
        context_length = 65536; # Hermes refuses less than 64k
      };
      # Send images straight to the models that load a vision file in llama-swap.nix.
      # The others get a text description instead.
      # Qwen4's chat template takes only these efforts. Without the list Hermes sends
      # "medium", gets a 400, and quietly falls back to "low".
      providers.custom.models = {
        qwen4-unsloth = {
          supports_vision = true;
          reasoning_efforts = qwen4Efforts;
        };
        qwen4-q3kxl = {
          supports_vision = true;
          reasoning_efforts = qwen4Efforts;
        };
        qwen4-official.reasoning_efforts = qwen4Efforts;
        qwen4-uncensored.reasoning_efforts = qwen4Efforts;
        "qwen3.8-unsloth".supports_vision = true;
        devstral-small-2.supports_vision = true;
      };
      # Where new sessions start. `/reasoning <level>` changes it per session;
      # `--global` can't save, since Nix owns the config.
      agent.reasoning_effort = "high";
      terminal.backend = "local";
      # NixOS: the Chromium bundled with Hermes links against libraries that
      # don't exist outside the FHS (libglib-2.0, etc.) and won't start.
      # Use the nixpkgs Chromium from home.packages instead.
      browser.executable_path = lib.getExe pkgs.chromium;
      approvals.mode = "smart";
      sessions.auto_archive = true;
      sessions.auto_archive_days = 14;
      # Shared skill directory scanned by every agent; put skills other agents
      # should see here (e.g. reddit-anonymous-access). Named agents get the
      # same setting directly in ~/.hermes/profiles/<name>/config.yaml.
      skills.external_dirs = [ "~/.agents/skills" ];
    };
  };
}
