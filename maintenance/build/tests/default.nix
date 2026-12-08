{ pkgs, self }:
pkgs.runCommand "omnixiah-build-overrides-test" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 ${./test.py} ${self + "/maintenance/build/build"}
  touch $out
''
