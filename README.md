# OpenMouseFlake

NixOS flake for [OpenMouse Desktop](https://github.com/OpenMouse-Project/Desktop) (`x86_64-linux`).
Packages the official prebuilt Linux binary (no compilation) with `autoPatchelfHook`, desktop integration, and all upstream `udev` rules for rootless device access.

## Install on NixOS (recommended)

Add the flake to your system `flake.nix`:

```nix
inputs.openmouse = {
  url = "github:Yuna404/OpenMouseFlake";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

Import the NixOS module and enable it:

```nix
{ inputs, ... }:
{
  imports = [ inputs.openmouse.nixosModules.default ];

  programs.openmouse-desktop.enable = true;
}
```

This installs `openmouse-desktop`, registers its `udev` rules (`services.udev.packages`), and enables `hardware.uinput.enable` (by default) so macros and devices work without `sudo` or `pkexec` at runtime.

> **Note on `sudo`:** no `sudo` or `pkexec` is needed to build or run the app. Only the standard NixOS rebuild (`nixos-rebuild switch`) needs root once to apply system `udev` rules.

## Included `udev` rules

The package ships `$out/lib/udev/rules.d/69-openmouse-desktop.rules` and `$out/libexec/openmouse-desktop-is-mouse` with `TAG+="uaccess"` (active desktop seat ACL only):

- USB mice & wireless receivers (`/dev/hidraw*`, detected dynamically via USB mouse interface / HID report descriptor)
- Virtual keyboard for macros (`/dev/uinput`)
- Logitech mouse spare keys for Toggle macros (`/dev/input/event*`, vendor `046d`)
- TC-Helicon GoXLR & GoXLR Mini (`/dev/bus/usb/*`, `1220:8fe0` and `1220:8fe4`)

If you prefer manual wiring instead of the module:

```nix
environment.systemPackages = [ inputs.openmouse.packages.x86_64-linux.default ];
services.udev.packages = [ inputs.openmouse.packages.x86_64-linux.default ];
hardware.uinput.enable = true;
```

## Try without installing

```sh
nix run github:Yuna404/OpenMouseFlake
```

(Without the NixOS `udev` rules active, `/dev/hidraw*` remains root-only.)

## Automatic updates

`.github/workflows/update.yml` runs every 6 hours (and on manual `workflow_dispatch`):

1. Runs `scripts/update.sh` to check `OpenMouse-Project/Desktop` latest release, update `sources.json` (version + SRI hash from the upstream `.sha256`), and resync `udev/` from the tagged `install-linux.sh`.
2. Runs `nix flake check --print-build-logs` to verify binary patching, `udevadm verify`, helper behavior, and NixOS module evaluation.
3. Commits and pushes automatically when all checks pass.
