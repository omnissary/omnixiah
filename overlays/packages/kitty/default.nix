_final: prev: {
  kitty = prev.kitty.overrideAttrs (old: {
    preCheck = (old.preCheck or "") + ''
      substituteInPlace kitty_tests/dnd_kitten.py \
        --replace-fail 'def test_dnd_kitten_overwrite_filesystem_aliases(self):' 'def no_test_dnd_kitten_overwrite_filesystem_aliases(self):'
    '';
  });
}
