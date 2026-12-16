{
  self,
  pkgs,
  ...
}:
rec {
  all = pkgs.symlinkJoin {
    name = "dux-edit-nixos-tests";
    paths = [
      nixos-module
      home-manager-module
    ];
  };

  nixos-module = import ./nixos-module.nix { inherit self pkgs; };

  home-manager-module = import ./home-manager-module.nix { inherit self pkgs; };
}
