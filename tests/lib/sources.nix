{
  pkgs,
  self,
}:

let
  inherit (self.lib.flakes) inputSources;
  root = "${./sources}";
  source = "/shared-source";
  flake = {
    outPath = root;
    inputs = {
      first = {
        outPath = source + "/subdir";
        sourceInfo.outPath = source;
        inputs.leaf.sourceInfo.outPath = "/absolute-input";
      };
      second = {
        outPath = source + "/subdir";
        sourceInfo.outPath = source;
        inputs.leaf.outPath = "/fallback-input";
      };
    };
  };
in
assert
  inputSources flake == [
    root
    source
    "/absolute-input"
    source
    "/fallback-input"
  ];
pkgs.writeText "omnixiah-sources-lib" "OK"
