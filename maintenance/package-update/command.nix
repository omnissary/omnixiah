let
  inherit (builtins)
    getEnv
    getFlake
    ;
  inherit (lib)
    attrByPath
    escapeShellArg
    escapeShellArgs
    getName
    getVersion
    splitString
    toList
    ;
  root = getEnv "PACKAGE_UPDATE_ROOT";
  system = getEnv "PACKAGE_UPDATE_SYSTEM";
  attrPath = getEnv "PACKAGE_UPDATE_ATTR_PATH";
  flake = getFlake "path:${root}";
  pkgs = flake.pkgs.${system};
  inherit (pkgs) lib;
  package = attrByPath (splitString "." attrPath) null pkgs;
  updateScript =
    if package == null then
      throw "package-update: package ${attrPath} does not exist"
    else
      package.updateScript or (throw "package-update: package ${attrPath} has no passthru.updateScript");
  command = map toString (toList (updateScript.command or updateScript));
in
pkgs.writeShellApplication {
  name = "omnixiah-package-update";
  text = ''
    export UPDATE_NIX_NAME=${escapeShellArg package.name}
    export UPDATE_NIX_PNAME=${escapeShellArg (getName package)}
    export UPDATE_NIX_OLD_VERSION=${escapeShellArg (getVersion package)}
    export UPDATE_NIX_ATTR_PATH=${escapeShellArg "pkgs.${system}.${attrPath}"}
    exec ${escapeShellArgs command}
  '';
}
