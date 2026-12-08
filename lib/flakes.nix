let
  inherit (builtins)
    attrValues
    fetchTree
    filter
    fromJSON
    pathExists
    readFile
    ;
in
{
  inputSources =
    flake:
    let
      lockFile = flake.outPath + "/flake.lock";
      nodes = if pathExists lockFile then (fromJSON (readFile lockFile)).nodes or { } else { };
      trees = filter (node: node ? locked && node.locked.type != "path") (attrValues nodes);
    in
    [ flake.outPath ] ++ map (node: (fetchTree (removeAttrs node.locked [ "dir" ])).outPath) trees;
}
