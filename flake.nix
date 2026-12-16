{
  description = "OpenMouse Desktop - native GPUI app for configuring gaming mice and keyboards (prebuilt binary + NixOS udev rules)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      openmouseOverlay = final: _prev: {
        openmouse-desktop = final.callPackage ./package.nix { };
      };
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ openmouseOverlay ];
      };
    in
    {
      packages.${system} = rec {
        inherit (pkgs) openmouse-desktop;
        default = openmouse-desktop;
      };

      apps.${system}.default = {
        type = "app";
        program = "${self.packages.${system}.default}/bin/openmouse-desktop";
        inherit (self.packages.${system}.default) meta;
      };

      overlays.default = openmouseOverlay;

      nixosModules = rec {
        openmouse-desktop = ./module.nix;
        default = openmouse-desktop;
      };

      checks.${system} =
        let
          pkg = self.packages.${system}.default;
          nixosEval = nixpkgs.lib.nixosSystem {
            inherit system;
            modules = [
              self.nixosModules.default
              {
                programs.openmouse-desktop.enable = true;
                fileSystems."/" = {
                  device = "/dev/null";
                  fsType = "ext4";
                };
                boot.loader.grub.enable = false;
                system.stateVersion = "25.05";
              }
            ];
          };
        in
        {
          package = pkg;

          udev-rules = pkgs.runCommand "openmouse-udev-check" {
            nativeBuildInputs = [ pkgs.systemd ];
          } ''
            test -x "${pkg}/bin/openmouse-desktop"
            test -x "${pkg}/libexec/openmouse-desktop-is-mouse"
            test -f "${pkg}/lib/udev/rules.d/69-openmouse-desktop.rules"
            test -f "${pkg}/share/applications/app.openmouse.desktop.desktop"
            test -f "${pkg}/share/pixmaps/app.openmouse.desktop.png"

            # Ensure no hardcoded upstream /etc/udev or @ACCESS@ placeholder remains.
            ! grep -F '/etc/udev/openmouse-desktop-is-mouse' "${pkg}/lib/udev/rules.d/69-openmouse-desktop.rules"
            ! grep -F '@ACCESS@' "${pkg}/lib/udev/rules.d/69-openmouse-desktop.rules"
            grep -F 'TAG+="uaccess"' "${pkg}/lib/udev/rules.d/69-openmouse-desktop.rules"

            # Verify udev syntax with systemd's own validator.
            udevadm verify --resolve-names=late --no-style "${pkg}/lib/udev/rules.d/69-openmouse-desktop.rules"

            # Test the udev helper with an empty PATH (matching systemd-udevd).
            work=$(mktemp -d)
            trap 'rm -rf "$work"' EXIT

            # 1) Boot-protocol USB mouse -> exit 0
            mkdir -p "$work/mouse/1-1/1-1:1.0" "$work/mouse/node"
            printf '1\n' > "$work/mouse/1-1/bNumInterfaces"
            printf '03\n' > "$work/mouse/1-1/1-1:1.0/bInterfaceClass"
            printf '02\n' > "$work/mouse/1-1/1-1:1.0/bInterfaceProtocol"
            ln -s "$work/mouse/1-1/1-1:1.0" "$work/mouse/node/device"
            env -i "${pkg}/libexec/openmouse-desktop-is-mouse" "$work/mouse/node"

            # 2) Non-boot mouse via HID report descriptor (Usage Page Generic Desktop, Usage Mouse, Collection App) -> exit 0
            mkdir -p "$work/desc/1-2/1-2:1.0/hid0" "$work/desc/node"
            printf '1\n' > "$work/desc/1-2/bNumInterfaces"
            printf '03\n' > "$work/desc/1-2/1-2:1.0/bInterfaceClass"
            printf '00\n' > "$work/desc/1-2/1-2:1.0/bInterfaceProtocol"
            printf '\x05\x01\x09\x02\xa1\x01' > "$work/desc/1-2/1-2:1.0/hid0/report_descriptor"
            ln -s "$work/desc/1-2/1-2:1.0/hid0" "$work/desc/node/device"
            env -i "${pkg}/libexec/openmouse-desktop-is-mouse" "$work/desc/node"

            # 3) Keyboard-only HID device -> exit 1
            mkdir -p "$work/kbd/1-3/1-3:1.0/hid0" "$work/kbd/node"
            printf '1\n' > "$work/kbd/1-3/bNumInterfaces"
            printf '03\n' > "$work/kbd/1-3/1-3:1.0/bInterfaceClass"
            printf '01\n' > "$work/kbd/1-3/1-3:1.0/bInterfaceProtocol"
            printf '\x05\x01\x09\x06\xa1\x01' > "$work/kbd/1-3/1-3:1.0/hid0/report_descriptor"
            ln -s "$work/kbd/1-3/1-3:1.0/hid0" "$work/kbd/node/device"
            ! env -i "${pkg}/libexec/openmouse-desktop-is-mouse" "$work/kbd/node"

            touch "$out"
          '';

          # Runs NixOS's own udev rule builder (path checks + udevadm verify + module wiring).
          nixos-udev =
            assert nixosEval.config.hardware.uinput.enable;
            nixosEval.config.environment.etc."udev/rules.d".source;
        };
    };
}
