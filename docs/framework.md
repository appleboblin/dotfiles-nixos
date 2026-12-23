# Framework laptop

[← README](../README.md)

Both Framework 13 boards use the config in `hosts/framework/`. The only difference is one small file per board.

| Host              | Board          | File        | What the file adds                                              |
| ----------------- | -------------- | ----------- | --------------------------------------------------------------- |
| `framework`       | Ryzen 7040     | `amd.nix`   | The nixos-hardware module for the AMD board, `amdgpu_top`, and [Secure Boot](#secure-boot) |
| `framework-intel` | Intel 12th-gen | `intel.nix` | The nixos-hardware module for the Intel board, and `intel-gpu-tools` |

No machine runs `framework-intel` yet. It's there for when the old Intel board goes into its own case. Because it shares everything else with `framework`, it stays up to date without any extra work. After the first install, its hostname will still be `framework`, so switch once with `nh os switch -H framework-intel`.

Everything below applies to both boards, except Secure Boot.

## Presentation mode

When an external display is plugged in, `Mod+P` cycles through three modes: off, extend, and mirror, then back to off. If no external display is connected, the key does nothing. The logic is in `pkgs/umbriel-tools/src/present.rs`; the keybind, window rules, and `present-watch` service are in `hosts/framework/present.nix`.

| Mode   | External display                              | Laptop screen                                                   |
| ------ | --------------------------------------------- | --------------------------------------------------------------- |
| Off    | Works the way Umbriel normally handles it     | Normal                                                          |
| Extend | A separate screen with its own workspaces     | Normal, with a small live preview of the external display in the bottom-right corner |
| Mirror | Shows the laptop screen, fullscreen           | Normal                                                          |

A few things happen along the way:

- When you switch to extend or mirror, Noctalia's caffeine and Do Not Disturb turn on, so the screen won't lock and notifications won't pop up. They turn off again when you go back to off.
- If you unplug the display during extend or mirror, the laptop goes back to off by itself.
- If more than one external display is connected, it uses the first one by name, so `DP-1` comes before `DP-2`. It stays on that display until you go back to off.
- The laptop screen is 3:2, so mirroring to a 16:9 display leaves black bars on the left and right. Use extend if you want to fill the external screen.
- Apps that block screen capture, like Proton Pass, Vesktop, Fluxer, and Element, don't show up in the mirror or the preview. You see whatever is behind them instead.

You can also use the `present` command in a terminal:

```sh
present            # same as pressing Mod+P
present status     # prints off, extend, or mirror
present extend     # switch straight to a mode (extend, mirror, or off)
```

Behind the scenes, wl-mirror runs as a user service called `present-mirror`. A second service, `present-watch`, notices when the display is unplugged. It only runs while presenting, so presentation mode uses no battery when it's off. Two Umbriel quirks shaped how this works, and [troubleshooting](troubleshooting.md#wl-mirror-windows) explains them.

## Power, battery, and sleep

Closing the lid suspends the laptop, and Noctalia locks the screen first. If an external display is connected, closing the lid doesn't suspend. That's logind's default behaviour.

The power button locks the screen instead of shutting down.

When idle, Noctalia locks the screen after 5 minutes, turns it off after 10, and suspends after 15.

`low-battery-shutdown.nix` protects the battery during sleep. Before the laptop suspends, it sets an alarm to wake up and check the battery. If the laptop is on battery and below 20%, it shuts down. Otherwise it goes back to sleep. This works with the lid open or closed. If the lid is open, the screen may light up for a few seconds during a check. Opening the lid, or pressing a key while it's open, wakes the laptop normally.

The more charge there is, the longer the laptop sleeps between checks. It waits 15 minutes for each percent above 20%, but never less than 30 minutes or more than 4 hours. At 36% or more it checks every 4 hours, and at 30% it waits two and a half hours.

While the laptop is awake, UPower treats 10% as critical and shuts it down at 5%.

`powertop --auto-tune` runs at boot. You can change the power profile from Noctalia's control center.

## Bluetooth

Bluetooth remembers whether you left it on or off, no matter how you changed it. The state is saved at shutdown and restored at boot by `bluetooth-power.nix`. On the very first boot nothing is saved yet, so Bluetooth starts on.

## pCloud

pCloud only runs when the laptop is on Wi-Fi and plugged in. `pcloud.nix` checks every 2 minutes. `pcloud-triggers.nix` also runs the check as soon as Wi-Fi connects or disconnects or the charger is plugged in or out, so those changes take effect within a few seconds.

- It starts pCloud when the laptop is on Wi-Fi and AC power.
- It stops pCloud right away if you turn Wi-Fi off, or if the battery drops below 15% while unplugged.
- It waits a while before stopping pCloud in other cases. It waits 5 minutes after losing the Wi-Fi connection and 10 minutes after you unplug.
- pCloud also stops before the laptop sleeps. If pCloud gets killed, its drive is unmounted cleanly.

## Secure Boot

Only the Ryzen board uses this. `secure-boot.nix` replaces the normal systemd-boot setup with [Lanzaboote](https://github.com/nix-community/lanzaboote), which signs the boot loader and every generation in the boot menu. The keys belong to this laptop and are stored in `/var/lib/sbctl`, on the encrypted disk. The firmware refuses to start anything that isn't signed with a key it knows.

Secure Boot only helps if nobody else can turn it off, so set a supervisor password in the firmware settings.

### Setting it up

Do these steps in order. If you turn on Secure Boot before everything is signed, the laptop won't start until you turn it off again. Have a NixOS USB stick ready before you begin.

1. Create the keys with `sudo nix run nixpkgs#sbctl -- create-keys`. On a new install, skip this step, because the first boot creates them.
2. Rebuild, then run `sudo sbctl verify`. Everything in `EFI/BOOT`, `EFI/systemd`, and `EFI/Linux` has to be signed. The files in `EFI/nixos` are not signed, and that's expected, because the signed files check their hashes.
3. Reboot with Secure Boot still off, and make sure the laptop starts normally.
4. Run `systemctl reboot --firmware-setup` and open "Administer Secure Boot". Under "PK Options", "KEK Options", and "DB Options", delete each signature one at a time. Leave "DBX Options" alone. Don't use "Erase all Secure Boot Settings", because it's broken on most Framework models. Press F10 to save.
5. Back in NixOS, `sudo sbctl status` should say that Setup Mode is enabled. Run `sudo sbctl enroll-keys --microsoft --firmware-builtin`. The two options keep the Microsoft and Framework keys, which firmware updates need.
6. Go back to the firmware settings, turn on "Enforce Secure Boot" under "Administer Secure Boot", and save.
7. Check that `bootctl status` says `Secure Boot: enabled (user)`.

### Living with it

- Rebuilds sign new generations by themselves.
- Don't switch to a config from before `secure-boot.nix` was added, or to a branch without it, while Secure Boot is on. It would install an unsigned boot loader. Picking an older generation in the boot menu is fine.
- The NixOS USB stick isn't signed, so turn Secure Boot off before you start from it.
- If the laptop doesn't start, turn off "Enforce Secure Boot" in the firmware settings. It will start as it did before, and you can fix the problem from there.
- To remove Secure Boot for good, turn it off in the firmware settings first, then remove the import from `amd.nix` and rebuild.

## Fingerprint reader

The fingerprint reader is enabled, and its service restarts a couple of seconds after every resume. Fingerprints are turned off for console login, the login screen, and every way to become root: `sudo`, `su`, `run0`, `pkexec`, and the graphical admin prompts. A fingerprint alone is never enough for those.

## SSH

The laptop only accepts SSH over Tailscale, so Tailscale has to be on to reach it. Port 22 is closed on every other network, the home network included. Only key login is allowed, and root can't log in.

## Snapshots

Sanoid takes a ZFS snapshot of `/home` every hour and keeps it for a day, and keeps one a day for two weeks. The system itself isn't snapshotted, because the boot menu already lets you go back to an older generation.

To get a file back, copy it out of `/home/.zfs/snapshot/`. Each folder there is one snapshot, named after the time it was taken, and holds the whole of `/home` as it was then. The `.zfs` folder doesn't show up in a listing, but you can open it by its path. `zfs list -t snapshot` lists the snapshots and how much space each one holds.

A deleted file keeps using space until the last snapshot that holds it expires, so freeing space after deleting something big can take up to two weeks. To free it sooner, delete the snapshots with `sudo zfs destroy NIXROOT/home@<name>`.

## Disk alerts

The laptop shows a notification when the disk has a problem or space runs low. [Disk alerts](layout.md#disk-alerts) explains what it checks and how to test it.

## Display

The built-in screen (`eDP-1`) runs at 2256×1504 and 60 Hz with no scaling. It has workspaces 1 to 9 plus `stuff`. Fonts are set larger on this host: GTK uses 21, foot uses 17, and Zed uses 20 for the interface and 21 for code.

## kanata

The built-in keyboard uses the Graphite layout through kanata. The [keybinds page](keybinds.md#kanata-framework-built-in-keyboard) describes the layers.
