{
  self,
  pkgs,
  ...
}:
pkgs.testers.runNixOSTest {
  name = "dux-edit-nixos-module";

  nodes.machine = {
    imports = [
      self.nixosModules.dux-edit
    ];

    users.users.duxlabs = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
    };

    programs.dux-edit.enable = true;

    system.stateVersion = "25.11";
  };

  testScript = ''
    machine.wait_for_unit("multi-user.target")

    machine.succeed("command -v dedit")
    machine.succeed("su -- duxlabs -c 'dedit --help >/dev/null'")
    machine.succeed("grep -q hunspell $(readlink -f $(command -v dedit))")
    machine.succeed("test -f /run/current-system/sw/share/applications/dev.duxlabs.edit.desktop")
    machine.succeed("test -f /run/current-system/sw/share/polkit-1/actions/dev.duxlabs.edit.policy")
    machine.succeed("grep -q '/bin/.dedit-wrapped' /run/current-system/sw/share/polkit-1/actions/dev.duxlabs.edit.policy")
  '';
}
