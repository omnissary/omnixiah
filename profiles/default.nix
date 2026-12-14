{
  inputs,
  lib,
}:

let
  inherit (builtins) attrValues toJSON;
  inherit (lib)
    concatMapStringsSep
    defaultTo
    mapAttrs'
    mkBefore
    mkDefault
    nameValuePair
    ;
  inherit (import (inputs.self + "/lib/flakes.nix")) inputSources;
in
{
  base =
    {
      config,
      omnixiahRootFlake,
      pkgs,
      ...
    }:
    let
      inherit (pkgs) writeText;
      cfg = config.omnixiah.nix;
      overlaysFile = writeText "omnixiah-overlays.nix" ''
        let
          inherit (builtins) getFlake;
        in
        [
          ${concatMapStringsSep "\n" (
            entry: ''(getFlake "${entry.flake}").overlays.${toJSON entry.name}''
          ) cfg.overlays}
        ]
      '';
    in
    {
      key = "omnixiah/profiles/base";
      imports = [
        inputs.disko.nixosModules.default
        inputs.home-manager.nixosModules.default
        inputs.nix-topology.nixosModules.default
        inputs.sops.nixosModules.default
        ./base.nix
      ]
      ++ attrValues (import (inputs.self + "/modules") { inherit lib; });
      nixpkgs = {
        config.allowUnfree = mkDefault true;
        overlays = mkBefore (map (entry: entry.flake.overlays.${entry.name}) cfg.overlays);
      };
      omnixiah.nix = {
        overlays = mkBefore [ { flake = inputs.self; } ];
        sources.omnixiah = inputs.self.outPath;
      };
      nix.nixPath = [
        "nixpkgs=/etc/omnixiah/nixpkgs"
        "nixpkgs-overlays=/etc/omnixiah/overlays.nix"
        "/etc/omnixiah"
      ];
      environment.etc =
        mapAttrs' (name: source: nameValuePair "omnixiah/${name}" { inherit source; }) cfg.sources
        // {
          "omnixiah/nixpkgs".source = defaultTo pkgs.path config.nixpkgs.flake.source;
          "omnixiah/overlays.nix".source = overlaysFile;
        };
      _module.args.omnixiahRootFlake = mkDefault inputs.self;
      system.extraDependencies = inputSources omnixiahRootFlake;
    };

  allwinner = ./allwinner;
  chip = ./allwinner/chip;
  debug = ./debug.nix;
  microvm = ./microvm.nix;
  orangepi-3b = ./rockchip/orangepi-3b.nix;
  pocketchip = ./allwinner/pocketchip;
  qemu = ./qemu.nix;
  rockchip = ./rockchip;
}
