{
  config,
  lib,
  ...
}@args:
let
  cfg = config.programs.dux-edit;
in
{
  imports = [ (import ./options.nix args) ];

  disabledModules = [ "programs/dux-edit.nix" ];

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    environment.pathsToLink = [ "/share/polkit-1" ];
  };
}
