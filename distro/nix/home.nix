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

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];
  };
}
