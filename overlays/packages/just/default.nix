_final: prev: {
  just = prev.just.overrideAttrs (old: {
    checkFlags = (old.checkFlags or [ ]) ++ [
      "--skip=non_unicode::non_unicode_invocation_directory_is_an_error"
      "--skip=non_unicode::non_unicode_sibling_files_are_ignored"
      "--skip=non_unicode::warn_for_non_unicode_invocation_directory"
      "--skip=non_unicode::warn_for_non_unicode_justfile_path"
    ];
  });
}
