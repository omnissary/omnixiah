let
  inherit (builtins)
    attrNames
    concatMap
    fromJSON
    isList
    pathExists
    readFile
    ;
in
{
  inputSources =
    flake:
    let
      lockFile = flake.outPath + "/flake.lock";
      lock = fromJSON (readFile lockFile);
      walk =
        node: inputs:
        let
          edges = lock.nodes.${node}.inputs or { };
        in
        concatMap (
          name:
          let
            edge = edges.${name};
            input = inputs.${name};
          in
          if isList edge then
            [ ]
          else
            [ "${input.sourceInfo.outPath or input.outPath}" ] ++ walk edge (input.inputs or { })
        ) (attrNames edges);
    in
    [ flake.outPath ] ++ (if pathExists lockFile then walk lock.root (flake.inputs or { }) else [ ]);
}
