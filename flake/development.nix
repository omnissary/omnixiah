{
  inputs,
  lib,
  self,
  ...
}:

let
  inherit (builtins) concatStringsSep tail;
  inherit (self.lib.flakes) inputSources;
  inherit (lib)
    mapAttrs'
    nameValuePair
    ;

  mkModuleChecks =
    {
      pkgs,
      system,
    }:
    let
      moduleTests = import (self + "/tests") {
        inherit
          inputs
          pkgs
          self
          system
          ;
      };
    in
    mapAttrs' (name: test: nameValuePair "module-${name}" test) moduleTests;
in
{
  perSystem =
    {
      config,
      pkgs,
      system,
      ...
    }:
    {
      checks = mkModuleChecks { inherit pkgs system; } // {
        maintenance-build = import (self + "/maintenance/build/tests") { inherit pkgs self; };
        maintenance-fork-sync = import (self + "/maintenance/fork-sync/tests") { inherit pkgs self; };
        maintenance-package-update = import (self + "/maintenance/package-update/tests") {
          inherit pkgs self;
        };
      };

      devShells.default = pkgs.mkShellNoCC {
        FLAKE_INPUTS = concatStringsSep " " (tail (inputSources self));

        packages = with pkgs; [
          ast-grep
          git
          just
          jq
          python3
          config.treefmt.build.wrapper
        ];
      };

      treefmt = {
        projectRootFile = "flake.nix";

        programs.shellcheck.enable = true;

        programs.deadnix.enable = true;
        programs.deadnix.priority = 1;
        programs.deadnix.no-lambda-arg = true;

        programs.statix.enable = true;
        programs.statix.priority = 2;

        programs.nixfmt.enable = true;
        programs.nixfmt.priority = 3;
      };
    };
}
