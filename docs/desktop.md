# Desktop

[← README](../README.md)

The desktop's config is in `hosts/desktop/`.

## Monitors and bars

`monitors.nix` gives the two monitors names so the rest of the config can refer to them.

| Name     | Output | Bar                                                                          |
| -------- | ------ | ---------------------------------------------------------------------------- |
| `middle` | `DP-1` | A horizontal bar with the launcher, workspaces, volume, RAM, CPU, network, clock, and notifications |
| `left`   | `DP-2` | A vertical bar, since this monitor is portrait. It shows workspaces, media, the tray, caffeine, Bluetooth, and the clock. |

Each monitor has a login box on the lock screen. `DP-1` also shows the time and date, and `DP-2` shows an audio visualizer.

## Idle

Noctalia handles idle in four steps.

| After      | What happens                                         |
| ---------- | ---------------------------------------------------- |
| 10 minutes | The screen locks                                     |
| 15 minutes | The screen turns off                                 |
| 30 minutes | The PC suspends, unless media is playing             |
| 2 hours    | The PC suspends even if media is playing             |

## GPU and Ollama

The AMD GPU is set up for ROCm, so compute apps can use it. `lact` is installed to manage the GPU, and `amdgpu_top` shows what it's doing.

Ollama is installed with ROCm support, but it doesn't start at boot. The first request to `192.168.88.3:11434` starts it, and it stops after 30 minutes without one. The firewall only lets one machine on the local network reach that address, `192.168.88.2`. Devices on Tailscale can't reach it. Models stay loaded for 30 minutes after their last use. The context is capped at 16k tokens to leave some free video memory.

To use it on the desktop itself, put the address in front, as in `OLLAMA_HOST=192.168.88.3 ollama list`. That starts it too. Plain `ollama list` goes to `127.0.0.1`, which only works while Ollama is already running. That's on purpose: every open OpenCode asks there for the model list all day, and would never let Ollama stop. `sudo systemctl start ollama` doesn't work any more, because it stops again right away.

## Local models (llama-swap)

`hosts/desktop/llama-swap.nix` serves the local models in `~/models` at one OpenAI-compatible address, `http://127.0.0.1:8090/v1`. A request names the model, and llama-swap starts it, unloading whichever was loaded. The first request to a model waits for it to load (about 40 to 60 seconds). Each model unloads after 15 minutes idle. llama-swap itself runs all the time but holds no video memory.

| Name | Model |
|---|---|
| `qwen4-unsloth` | Qwen4 35B-A3B, Unsloth UD-IQ4_XS, the default |
| `qwen4-official` | Qwen4 35B-A3B, Ollama's official Q4_K_M, a hard link into the `~/models/ollama` store |
| `qwen4-uncensored` | Qwen4 35B-A3B, AtomicChat AD-IQ4_XS, which doesn't refuse |
| `devstral-small-2` | Devstral Small 2 24B (Mistral's coding model), Unsloth UD-Q4_K_XL. Its context memory is stored at 8 bits to fit 64k. Sees images. |
| `qwen3.8-unsloth` | Qwen3.8 27B, Unsloth UD-Q4_K_XL. The Pi uses the same model through the system Ollama, but that Ollama's store is private to its service, so this is a second copy. |

All of them run with 64k context and tool calls. `qwen4-unsloth`, `qwen3.8-unsloth` and `devstral-small-2` also see images: each loads its model's vision file (`mmproj-BF16.gguf` beside the model), and `hermes.nix` marks them with `supports_vision`, so Hermes sends them images directly. The other two have no room left for a vision file at 64k, so Hermes gives them a text description of an image instead. llama-swap also has a web page at `http://127.0.0.1:8090/ui` showing the models, and `curl http://127.0.0.1:8090/running` shows which one is loaded. `journalctl --user -u llama-swap` shows the log. To add a model, add an entry to `llama-swap.nix`.

Only one fits in the 24 GB card. If the system Ollama above is loaded for the Pi, a model here won't fit and the request fails. Stop one first.

## Hermes Agent

[Hermes Agent](https://github.com/NousResearch/hermes-agent) is set up in `hosts/desktop/hermes.nix`. Run `hermes` in a terminal, or open the desktop app: "Hermes" in the launcher, or `hermes-desktop`. Both use the same settings, memory and sessions in `~/.hermes`. It uses the models above, starting with `qwen4-unsloth`. Start with another model with `hermes -m qwen4-official`. Inside Hermes, `/model` switches for the rest of the session; Hermes's docs write it as `/model custom:qwen4-uncensored`. It needs at least 64k tokens of context, so the 16k system Ollama won't do.

Hermes runs shell commands on the desktop as you. Approvals are set to `manual`, so it asks before every command it flags as risky. There's no messaging gateway and no service starts at login. Running `hermes` does start a small local helper (`hermes gateway run --sessions-only --idle-exit`) that keeps sessions and is meant to quit by itself once idle. If one is left behind, `pkill -f 'hermes_cli.main.*gateway run'` stops it.

The settings in `hermes.nix` are merged into `~/.hermes/config.yaml` on every `rebuild`. Because Nix manages the config, `hermes config set` and `hermes model` refuse to change anything, so add or change settings under `settings` in `hermes.nix`. Memory, sessions and skills also live in `~/.hermes`, and Nix leaves them alone.

## Torrents through Proton VPN

Transmission is off by default and only gets turned on when it's needed. While it's off, the VPN tunnel, the port forwarding, and Tremotesf are off too. To turn it on, set `services.transmission.enable` to `true` in `hosts/desktop/configuration.nix` and run `rebuild`. Set it back to `false` when you're done. Downloads stay on the disk after that, so move or delete the ones you don't need.

When it's on, Transmission runs as a system service, and `custom.transmission.vpn.enable` keeps it inside a network namespace called `proton` (set up by [VPN-Confinement](https://github.com/Maroka-chan/VPN-Confinement)). The only way out of that namespace is a WireGuard tunnel to Proton, so if the tunnel goes down Transmission has no internet at all. That's the kill switch. The rest of the system doesn't use the VPN.

To set it up, do this once before turning it on:

1. On the Proton website, create a WireGuard config for a **P2P** server with **NAT-PMP (port forwarding)** turned on.
2. Add `PersistentKeepalive = 25` to its `[Peer]` section, so the tunnel stays up for incoming peers.
3. Save it as `/etc/wireguard/proton-transmission.conf`, owned by root, with `chmod 600`. It stays out of the Nix store and out of git.

Open the web UI at `http://192.168.15.1:9091`, or use Tremotesf with server `192.168.15.1` and port `9091`. Magnet links open in Tremotesf. Only the desktop itself can reach the daemon. The desktop app `transmission-gtk` isn't installed, because it runs its own torrents outside the VPN.

Downloads go to `/var/lib/transmission/Downloads`. The user is in the `transmission` group, and the folder and new files are group-writable, so finished torrents can be moved or deleted without sudo. The group takes effect after logging out and back in.

`proton-natpmp` asks Proton for a forwarded port every 45 seconds, opens it in the namespace's firewall, and sets it as Transmission's peer port. The port can change when the tunnel reconnects.

Useful checks:

- `systemctl status proton proton-tunnel transmission proton-natpmp`
- `sudo ip netns exec proton wg show` shows the tunnel.
- `sudo ip netns exec proton curl https://ipinfo.io` should show a Proton address, not your own.
- `journalctl -u proton-natpmp` shows the forwarded port.

## Gaming

The desktop turns on `custom.games`. That installs Steam with Proton GE, Remote Play, and local network game transfers, along with r2modman, Prism Launcher, and Lutris. Xbox controllers work through the `xone` driver.

## Waking up

You can wake the desktop over the network with wake-on-LAN on `enp2s0`. From another machine, run `wakeonlan <MAC>`.

Waking from USB is set per device in `udev.extraRules`. Two devices are allowed to wake the PC and one isn't. Waking from Bluetooth stopped working, so it isn't used.

## Differences from the laptop

- SSH also works from any local network. The laptop only accepts it over Tailscale.
- It always reaches `192.168.88.0/24` directly, even while Tailscale is on. `ip route get 192.168.88.2` should show `dev enp5s0`. The laptop needs Tailscale's routes to reach that network from elsewhere, so it doesn't have this.
- Bluetooth turns on at boot, with experimental features and fast connect enabled.
- The ZFS pool isn't encrypted.
- EasyEffects runs for audio processing.
- UDP port 5678 is open. MikroTik's Winbox uses it to find routers on the network.

## Music library on TrueNAS

`music-add <album folder | song>` uploads music to TrueNAS, where a beets app files it as `Artist/Album/NN Title`. It keeps the tags the files came with. The command and the app's files are in `pkgs/music-add/`.

- `music-add --tidy-preview`, then `--tidy-report`, shows how the old library would be filed. `--tidy` does it, `--tidy-stop` pauses it.
- The tidy fixes tags only where an album would fall apart: one album artist per album, no doubled values, one album per game in `Games/`, and `Top 40` songs as singles of their first artist. Old values are in `tidy-tags.tsv` next to `tidy.py`.
- `music-add --to-buy` lists albums with missing songs.
- When a song is there twice, the best copy stays and the other goes to `replaced` in the inbox share. Nothing is deleted.

A rebuild installs only the command. After changing a file in `pkgs/music-add/truenas/`, copy it over and restart the beets app:

```
scp pkgs/music-add/truenas/{*.yaml,*.sh,*.py} truenas:/mnt/zimablade/beets/
```

`compose.yaml` is what TrueNAS's "Install via YAML" got; changes to it also have to be made in the app's settings there.
