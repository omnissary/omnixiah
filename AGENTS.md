# Repository Guidelines

## Project Structure & Module Organization

Omnixiah is a NixOS spin built around reusable NixOS profiles.

- `flake.nix`: inputs, the overlaid `pkgs` package set, apps, checks, formatter, `profiles`, and `modules`.
- `modules/`: shared modules. `modules/default.nix` registers every file next to it, so adding `modules/tc.nix` is enough.
- `overlays/packages/<name>/`: package overlays, one directory per package, registered the same way. Patches are vendored next to the overlay that applies them and referenced by path, never fetched at build time, so builds do not depend on git.tatikoma.dev or any other patch host. A patch file is named after what it does, and its source URL stays as a comment directly above the reference; this is the one comment the no-comments rule allows.
- `profiles/`: profile modules, registered by name in `profiles/default.nix`.
  - `base`: distribution defaults, see the layers below.
  - `debug`, `qemu`: system profiles.
  - `microvm`: instantiated for every supported Linux system and exposed as the runnable `microvm` package and app.
  - `rockchip`: SoC family boot and image setup in `profiles/rockchip/default.nix`, driven by `hardware.rockchip.uBoot`.
  - `orangepi-3b`: board profile. A board is `profiles/rockchip/<board>.nix`, imports `./.`, selects its U-Boot (nixpkgs `pkgs.uboot*` when available, otherwise `pkgs.uboot-rockchip`), and is added to `boards` in `tests/modules/rockchip.nix`.
  - `allwinner`: SoC family boot and image setup in `profiles/allwinner/default.nix`, driven by `hardware.allwinner.uBoot`, with `pkgs.linuxPackages_allwinner` as the kernel. The image carries U-Boot at 8 KiB for SD boot; `system.build.felBoot` uploads the same U-Boot over USB for boards without SD, which then boots extlinux from USB storage.
  - `chip`: board profile for the NextThing C.H.I.P. (armv7l): U-Boot, device tree, RTL8723BS Wi-Fi and Bluetooth, power key. `hardware.allwinner.chip.storage` selects the root: `usb` (default) FEL-boots and mounts USB storage; `nand` (`profiles/allwinner/chip/nand.nix`) puts U-Boot and a UBI root in the MLC NAND in SLC mode. NAND mode uses `pkgs.uboot-allwinner.uBootCHIPNand` (the nixpkgs U-Boot with the NextThingCo/x-chip-uboot SLC-on-MLC patches rebased from v2022.01, booting extlinux from UBIFS through `sysboot ubi`), and exposes `system.build.nandImage` and `system.build.nandFlash` (FEL plus fastboot, after x-chip-tools `flash-fastboot.sh`). The NAND geometry, partition offsets, and fastboot `rootfs_a` slot name must stay in sync between `nand.nix`, `nand.dts`, and the U-Boot config.
  - `pocketchip`: board profile for the PocketC.H.I.P. It imports `chip` and adds the display, keyboard and touch overlay, the Fn keyboard layers for X and the console, touchscreen calibration, backlight access, and battery handling.
  - Allwinner boards are directories under `profiles/allwinner/<board>/` that import their parent board or `../.`, keep device tree overlays and other board data next to `default.nix`, take U-Boot from `pkgs.uboot-allwinner`, and are added to `boards` in `tests/modules/allwinner.nix`. armv7l has no binary cache, so consumers build these systems cross by setting `nixpkgs.buildPlatform` and `nixpkgs.hostPlatform`.

A directory is entered through its `default.nix`, and a file is named after what it is, never after the directory holding it: `modules/tc.nix`, not `modules/tc-module.nix`.

Three layers make up a system, and they must not be mixed:

- `modules/` declares options. Safe to import anywhere, including evaluations Omnixiah does not control.
- `profiles/base.nix` imports `modules/` and sets the distribution defaults. It declares the read-only marker `omnixiah.base` and must never touch `nixpkgs.*`.
- The nixpkgs instance (`nixpkgs.config` and `nixpkgs.overlays`) belongs to whoever constructs the system, and is applied by `lib.nixosSystem` alone.

Two entry points apply the base profile, and nothing else does:

- `lib.nixosSystem` passes the base and nixpkgs profiles as `extraModules`, so they survive `specialisation` with `inheritParentConfig = false`.
- `pkgs.omnixiah.runNixOSTest` passes the base profile as test `defaults`, reaching both nodes and containers. Nodes keep the host package set read-only; a consumer that configures `nixpkgs.*` inside a node sets `node.pkgsReadOnly = false` itself.

Any other evaluation -- a raw `import "${pkgs.path}/nixos"`, a `containers.<name>.config` -- gets no base profile and must import `profiles.base` explicitly. `tests/coverage.nix` asserts the entry points still carry it.

Use neighboring repositories as context only: `../infra/flake.nix` supplies the corpix `nixpkgs` input, `../microvm` is the MicroVM implementation, and `../nixpkgs` is useful for source inspection. Flake inputs must use remote URLs so CI does not depend on local paths.

Offline evaluation must work on installed systems. Flake input sources are part of the system configuration and must survive garbage collection. The base profile defaults to Omnixiah's own flake. Consumers pass `rootFlake = self` to `lib.nixosSystem` so source retention walks the consumer's lock graph using the inputs resolved for that same flake. Omnixiah exposes the selected root flake at `/etc/omnixiah/system`.

Omnixiah owns the installed system's legacy Nix paths. Keep `NIX_PATH` entries under `/etc/omnixiah` so their values stay stable across rebuilds. Consumers export overlays from their flakes and register them through `omnixiah.nix.overlays`, then add source aliases through `omnixiah.nix.sources`. The profile applies the same ordered overlays to the system package set and generates the legacy overlay file. Do not set a second `nixpkgs-overlays` entry or another `/etc` source tree in consumers.

## Build, Test, and Development Commands

Use the lowercase `justfile` as the command surface.

- `just profiles`: list profiles from `.#profiles`.
- `just eval`: evaluate the MicroVM configuration hostname.
- `just build [args...]`: wrap `nix build`, building the default MicroVM runner when no target is supplied.
- `just run`: run the MicroVM profile.
- `just lint`: run `nix flake check --show-trace`.
- `just test`: run all module tests from `.#lib.tests`.
- `just fmt`: run treefmt through `nix fmt`.

Use `just build` for builds so local input overrides are respected. This wrapper exists to temporarily redirect inputs, including transitive inputs, to mirrors without changing `flake.nix` or `flake.lock`. The gitignored root `.input-overrides.json` maps source hosts to GitHub owners, for example `{ "git.tatikoma.dev": "github:omnissary" }`. Matching repository names and locked revisions are retained. If the file is absent or contains `{}`, no overrides are applied. Override paths come from this repository's lock graph. Pass targets and flags as separate arguments, for example `just build .#nixosConfigurations.microvm-x86_64-linux.config.microvm.declaredRunner --no-link`.

Direct Nix commands are acceptable for debugging, but direct `nix build` bypasses the wrapper's local input overrides.

## Coding Style & Naming Conventions

Use two-space indentation for Nix files. Use lower camel case for Nix option-style names and kebab-case for files or directories. Place profile implementations in `profiles/<name>.nix`, register them in `flake.nix`, and construct systems with `lib.nixosSystem` so they receive the base profile. Order-sensitive list options such as `boot.kernelParams` must pin their order with `mkBefore` or `mkAfter` instead of relying on module evaluation order. Do not shadow generic Nixpkgs builders; Omnixiah-specific builders live under the `pkgs.omnixiah` namespace provided by `overlays/default.nix`.

In Nix files, bring helpers into scope with local inherit bindings instead of using qualified calls such as `lib.mkDefault`: `inherit (lib) mkDefault optionalAttrs ...;` and `inherit (builtins) attrNames filter listToAttrs ...;`. Keep each inherit list limited to names used in that file. Keep Nix prelude names such as `map`, `throw`, and `import` direct instead of inheriting them. Do not add explanatory code comments; improve structure or Markdown documentation instead.

The `pkgs` package set is an exception to the inherit rule. Usually use `with pkgs; [ ... ]` for package lists; use explicit `pkgs.<name>` references where they are clearer or needed. Avoid `inherit (pkgs)` for package names. Continue using inherit bindings for helpers from `lib` and `builtins`.

No shortcuts: follow the architecture, keep changes cohesive, and chase failures to their cause. Keep insecure or local-only VM behavior out of shared profiles.

## Store Paths

Nix has two kinds of file references: path values (`./foo`, `pkgs.path`, `modulesPath`, `./. + "/foo"`, anything a file inside a flake input refers to relative to itself) and strings with store context (`input.outPath`, `"${input}"` on a flake input, `config.nixpkgs.flake.source`, derivation outputs). Coercing a path value into a derivation, an option that becomes one (`environment.etc.<name>.source`, `src`, package lists), or a `"${...}"` string imports it into the store. If the path already lies in the store, the result is a second, identical copy named `<hash>-<original-hash>-<name>`.

Use path values only for repository files that are meant to be imported, and keep those small. When the tree is already in the store (flake inputs, nixpkgs, sources handed in through options), pass the string with context instead. Do not use `toString` on such a path to avoid the copy: it drops the context, so the tree silently stops being a dependency. When a package file from a flake input sets `src` relative to itself (`src = ./..;`), override `src` with the input's `outPath`.

Check for re-imports after adding a dependency, a source, or a package built from a flake input, and when a closure grows unexpectedly. A store path whose name embeds another store hash is a re-import:

```sh
drv=$(nix eval --raw .#nixosConfigurations.<name>.config.system.build.toplevel.drvPath)
nix-store -qR "$drv" | grep -E '^/nix/store/[0-9a-z]{32}-[0-9a-z]{32}-'
```

The command must print nothing. Inspect what remains with `nix path-info -rsh <toplevel>` and look for large `-source` trees. On cross-compiled systems, also check `nix path-info -r <toplevel> | grep -v -- -<target-triple>-` for build-platform packages that leaked into the runtime closure.

## Testing Guidelines

Tests under `tests/modules/` should exercise module evaluation or deterministic VM behavior for changed modules. Build VM tests with `pkgs.omnixiah.runNixOSTest` and evaluation tests with `lib.nixosSystem`; neither needs an explicit `profiles.base` import. Tests do not have internet access; assert generated configuration, evaluated options, local units, or local network state. Every profile should evaluate with `just eval <profile>`. Before submitting changes, run `just fmt`, `just test`, and `just lint`. CI in `.gitea/workflows/ci.yaml` runs `just lint` and `just test`.

## Commit & Pull Request Guidelines

Create one commit per feature. Keep each commit focused on that feature and include its implementation, tests, and documentation together.

Use multiline commit messages: a concise imperative subject prefixed by the affected area in lowercase, a colon, and a space (for example, `topology: integrate nix-topology` or `overlays: apply Omnixiah before consumer overlays`), a blank line, and a body explaining what was changed and why. Use `nix:` for flake input updates. Do not add AI attribution, AI-generated notices, or AI co-author trailers to commit messages.

For packaged software updates, set the package version to the new release or snapshot and use `<package>: <old version> -> <new version>` as the commit subject. This version transition is the exception to the imperative-subject rule. Explain source revision, hash, and other update details in the body when relevant.

Stage changes by explicit path (`git add <path>...`, `git rm <path>...`). Never use `git add -A`, `git add .`, or `git commit -a`: the working tree holds untracked local notes that must not be committed. Check `git diff --cached --stat` before every commit.

Pull requests should describe the changed profile or module, list commands run, and call out host assumptions such as KVM support.
