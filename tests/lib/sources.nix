{
  pkgs,
  self,
}:

let
  inherit (builtins)
    attrValues
    elem
    fetchTree
    filter
    fromJSON
    readFile
    removeAttrs
    ;
  lock = fromJSON (readFile (self.outPath + "/flake.lock"));
  retained = self.lib.flakes.inputSources self;
  expected = map (node: (fetchTree (removeAttrs node.locked [ "dir" ])).outPath) (
    filter (node: node ? locked && node.locked.type != "path") (attrValues lock.nodes)
  );
  missing = filter (path: !elem path retained) expected;
in
if missing == [ ] then
  pkgs.writeText "omnixiah-sources-lib" "OK"
else
  throw "Input sources miss lock nodes: ${toString (map baseNameOf missing)}"
