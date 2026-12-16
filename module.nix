{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.openmouse-desktop;
in
{
  options.programs.openmouse-desktop = {
    enable = lib.mkEnableOption "OpenMouse Desktop and its non-root udev rules";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.openmouse-desktop or (pkgs.callPackage ./package.nix { });
      defaultText = lib.literalExpression "pkgs.openmouse-desktop";
      description = "The OpenMouse Desktop package to install.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    services.udev.packages = [ cfg.package ];
    hardware.uinput.enable = lib.mkDefault true;
  };
}
