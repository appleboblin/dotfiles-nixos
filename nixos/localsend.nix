{
  lib,
  pkgs,
  ...
}:
{
  programs.localsend = {
    enable = lib.mkDefault true;
    openFirewall = true;
    # TODO: remove once nixpkgs localsend's launcher sets LD_LIBRARY_PATH correctly
    # (extraWrapProgramArgs leaves $out unexpanded and quotes the zlib path)
    package = pkgs.symlinkJoin {
      name = "localsend-ld-path-fix";
      paths = [ pkgs.localsend ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        for b in $out/bin/*; do
          wrapProgram "$b" --prefix LD_LIBRARY_PATH : ${
            lib.makeLibraryPath [ pkgs.zlib ]
          }:${pkgs.localsend}/app/localsend/lib
        done
      '';
    };
  };
}
