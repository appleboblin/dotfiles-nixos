# Secure Boot with Lanzaboote, which signs every generation with this machine's
# own keys. Read "Secure Boot" in docs/framework.md before changing this.
{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

  boot = {
    # Lanzaboote installs systemd-boot itself, and keeps the settings from nixos/boot.nix
    loader.systemd-boot.enable = lib.mkForce false;

    lanzaboote = {
      enable = true;
      # The private keys. They have to stay on the encrypted disk.
      pkiBundle = "/var/lib/sbctl";
      # Without this, install.sh fails on a new disk because there are no keys to
      # sign with. It does nothing when the keys exist.
      autoGenerateKeys.enable = true;
    };
  };

  environment.systemPackages = [ pkgs.sbctl ];
}
