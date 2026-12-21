{
  services.zfs = {
    autoScrub.enable = true;
    trim.enable = true;
  };

  fileSystems = {
    "/" = {
      device = "NIXROOT/root";
      fsType = "zfs";
    };

    "/boot" = {
      device = "/dev/disk/by-label/NIXBOOT";
      fsType = "vfat";
      options = [
        # Root only, because the boot loader's random seed is in here
        "fmask=0077"
        "dmask=0077"
      ];
    };

    "/home" = {
      device = "NIXROOT/home";
      fsType = "zfs";
    };
  };
}
