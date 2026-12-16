{
  config,
  lib,
  deditPkgs,
  ...
}:
let
  inherit (lib) types;
in
{
  options.programs.dux-edit = {
    enable = lib.mkEnableOption "Dux Edit";

    package = lib.mkOption {
      type = types.package;
      default = deditPkgs.dux-edit.override { duxQtRuntime = config.programs.dux-edit.duxQtRuntime.package; };
      defaultText = lib.literalExpression "deditPkgs.dux-edit.override { duxQtRuntime = config.programs.dux-edit.duxQtRuntime.package; }";
      description = "The Dux Edit package to use (defaults to be built from source against duxQtRuntime.package)";
    };

    duxQtRuntime = {
      package = lib.mkPackageOption deditPkgs "dux-qt-runtime" {
        extraDescription = "The Quickshell runtime library embedded in the dedit package (defaults to the pinned dux-qt-runtime flake input, built against this system's nixpkgs).";
      };
    };
  };
}
