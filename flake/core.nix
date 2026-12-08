{
  inputs,
  lib,
  self,
  ...
}:

let
  inherit (lib) genAttrs;

  defaultOverlay = import (self + "/overlays") { inherit inputs; };
  profiles = import (self + "/profiles") { inherit inputs lib; };
  extendedLib = import (self + "/lib") {
    inherit inputs lib profiles;
  };

  supportedSystems = import inputs.systems;
  packagesBySystem = genAttrs supportedSystems (
    system:
    import inputs.nixpkgs {
      inherit system;
      config.allowUnfree = true;
      overlays = [ defaultOverlay ];
    }
  );
in
{
  flake = {
    modules = import (self + "/modules") { inherit lib; };
    overlays = {
      default = defaultOverlay;
      omnixiah = defaultOverlay;
    };
    inherit profiles;
    lib = extendedLib;
    pkgs = packagesBySystem;
  };

  perSystem =
    { system, ... }:
    {
      _module.args.pkgs = packagesBySystem.${system};
    };
}
