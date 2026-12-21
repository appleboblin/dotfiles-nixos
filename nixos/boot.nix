{
  boot = {
    supportedFilesystems = [ "zfs" ];
    zfs.forceImportRoot = false;
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
        # Anyone at the keyboard could add init=/bin/sh and get a root shell
        editor = false;
      };
      timeout = 3;
      efi = {
        canTouchEfiVariables = true;
      };
    };

    # zram related
    kernel.sysctl = {
      "vm.swappiness" = 180;
      "vm.page-cluster" = 0;
      "vm.watermark_boost_factor" = 0;
      "vm.watermark_scale_factor" = 125;
    };
  };
}
