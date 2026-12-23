# Check the battery now and then during sleep, and shut down before it runs out.
# See "Power, battery, and sleep" in docs/framework.md.
{ pkgs, ... }:
let
  threshold = 20; # percent
  # The laptop loses about 1% an hour asleep, so this leaves plenty of room
  secondsPerPercent = 900; # sleep this long for each percent above the threshold
  minInterval = 1800;
  maxInterval = 14400;
  alarmFile = "/run/lowbat-alarm"; # when the alarm is due, in seconds since 1970

  arm = pkgs.writeShellApplication {
    name = "lowbat-arm";
    runtimeInputs = with pkgs; [
      coreutils
      util-linux
    ];
    text = ''
      rm -f ${alarmFile}
      bats=(/sys/class/power_supply/BAT*)
      # If the battery can't be read, check again as soon as possible
      capacity=$(<"''${bats[0]}/capacity") || capacity=0

      interval=$(( (capacity - ${toString threshold}) * ${toString secondsPerPercent} ))
      if (( interval < ${toString minInterval} )); then interval=${toString minInterval}; fi
      if (( interval > ${toString maxInterval} )); then interval=${toString maxInterval}; fi

      due=$(( $(date +%s) + interval ))
      rtcwake -m no -s "$interval"
      echo "$due" > ${alarmFile}
    '';
  };

  check = pkgs.writeShellApplication {
    name = "lowbat-check";
    runtimeInputs = with pkgs; [
      coreutils
      systemd
      util-linux
    ];
    text = ''
      bats=(/sys/class/power_supply/BAT*)
      bat=''${bats[0]}
      lid=$(cat /proc/acpi/button/lid/*/state 2>/dev/null || true)

      # The alarm woke the laptop if it was due within the last few seconds
      now=$(date +%s)
      due=$(cat ${alarmFile} 2>/dev/null || echo 0)
      alarm=0
      if (( now >= due - 2 && now <= due + 15 )); then alarm=1; fi

      # Lid open and no alarm = user woke it: normal resume
      if [[ "$lid" != *closed* ]] && (( !alarm )); then
        rtcwake -m disable
        exit 0
      fi

      # A failed read must not stop the script, or the laptop stays awake
      # with the lid closed. Fall through to suspending again instead.
      status=$(<"$bat/status") || status=unknown
      capacity=$(<"$bat/capacity") || capacity=100
      if [[ $status == Discharging ]] && (( capacity < ${toString threshold} )); then
        systemd-run --on-active=2 systemctl poweroff
      else
        # Don't call suspend from inside suspend.target
        systemd-run --on-active=5 systemctl suspend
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
        ExecStart = "${arm}/bin/lowbat-arm";
      };
    };
    lowbat-check = {
      description = "Suspend again or power off after a battery check wake";
      wantedBy = [ "suspend.target" ];
      after = [ "systemd-suspend.service" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${check}/bin/lowbat-check";
      };
    };
  };
}
