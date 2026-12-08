{ pkgs, ... }:
let
  threshold = 20; # percent
  interval = 1800; # seconds between checks while asleep
  rtcwake = "${pkgs.util-linux}/bin/rtcwake";
  systemctl = "${pkgs.systemd}/bin/systemctl";

  check = pkgs.writeShellApplication {
    name = "lowbat-check";
    runtimeInputs = [
      pkgs.util-linux
      pkgs.coreutils
    ];
    text = ''
      bats=(/sys/class/power_supply/BAT*)
      bat=''${bats[0]}
      lid=$(cat /proc/acpi/button/lid/*/state 2>/dev/null || true)

      # Lid open = user woke it: normal resume
      if [[ "$lid" != *closed* ]]; then
        rtcwake -m disable
        exit 0
      fi

      # A failed read must not stop the script, or the laptop stays awake
      # with the lid closed. Fall through to suspending again instead.
      status=$(<"$bat/status") || status=unknown
      capacity=$(<"$bat/capacity") || capacity=100
      if [[ $status == Discharging ]] && (( capacity < ${toString threshold} )); then
        ${pkgs.systemd}/bin/systemd-run --on-active=2 ${systemctl} poweroff
      else
        # Don't call suspend from inside suspend.target
        ${pkgs.systemd}/bin/systemd-run --on-active=5 ${systemctl} suspend
      fi
    '';
  };
in
{
  systemd.services = {
    lowbat-arm = {
      description = "Arm RTC wake to check battery during suspend";
      wantedBy = [ "suspend.target" ];
      before = [ "systemd-suspend.service" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${rtcwake} -m no -s ${toString interval}";
      };
    };
    lowbat-check = {
      description = "Power off if woken with lid closed and low battery";
      wantedBy = [ "suspend.target" ];
      after = [ "systemd-suspend.service" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${check}/bin/lowbat-check";
      };
    };
  };
}
