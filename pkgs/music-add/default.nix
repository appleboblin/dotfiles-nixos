{
  writeShellApplication,
  openssh,
  rsync,
}:
writeShellApplication {
  name = "music-add";
  runtimeInputs = [
    openssh
    rsync
  ];
  text = builtins.readFile ./music-add.sh;
}
