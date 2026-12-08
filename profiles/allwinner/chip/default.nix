{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (builtins) replaceStrings;
  inherit (lib)
    any
    elem
    filter
    hasPrefix
    mesonBool
    mesonEnable
    mkDefault
    mkForce
    mkIf
    mkOverride
    optionalAttrs
    remove
    ;

  nand = config.hardware.allwinner.chip.storage == "nand";

  rtl8723bsFirmware = pkgs.runCommand "rtl8723bs-firmware" { } ''
    mkdir -p $out/lib/firmware/rtlwifi $out/lib/firmware/rtl_bt
    cp ${pkgs.linux-firmware}/lib/firmware/rtlwifi/rtl8723bs* $out/lib/firmware/rtlwifi/
    cp ${pkgs.linux-firmware}/lib/firmware/rtl_bt/rtl8723bs* $out/lib/firmware/rtl_bt/
  '';

  systemdSearchPath = pkgs.path + "/nixos/modules/system/boot/systemd-search-path.patch";

  # Mali-400 (lima) with softpipe as the fallback. The default mesa build
  # links LLVM and clang for llvmpipe, rusticl and the CLC compilers, none of
  # which lima or softpipe need, and they would take most of the NAND.
  mesa =
    (pkgs.mesa.override {
      galliumDrivers = [
        "lima"
        "softpipe"
      ];
      vulkanDrivers = [ ];
      vulkanLayers = [ ];
      eglPlatforms = [ "x11" ];
      enablePatentEncumberedCodecs = false;
      withValgrind = false;
    }).overrideAttrs
      (old: {
        preConfigure = "";
        mesonFlags =
          filter (
            flag:
            !any (option: hasPrefix "-D${option}=" flag) [
              "clang-libdir"
              "gallium-rusticl"
              "gallium-rusticl-enable-drivers"
              "teflon"
              "intel-rt"
              "video-codecs"
            ]
          ) old.mesonFlags
          ++ [
            (mesonEnable "llvm" false)
            (mesonBool "gallium-rusticl" false)
            (mesonBool "teflon" false)
            (mesonEnable "intel-rt" false)
            (mesonEnable "gallium-va" false)
          ];
        buildInputs = filter (
          input:
          !elem input [
            pkgs.mesa.llvmPackages.clang
            pkgs.mesa.llvmPackages.clang-unwrapped
            pkgs.mesa.llvmPackages.libllvm
            pkgs.mesa-libclc
            pkgs.spirv-llvm-translator
          ]
        ) old.buildInputs;
        postInstall = old.postInstall + ''
          mkdir -p $spirv2dxil
        '';
        postFixup = replaceStrings [ " $opencl/lib/libRusticlOpenCL.so" ] [ "" ] old.postFixup;
      });
in

{
  imports = [
    # ast-grep-ignore: nix-no-parent-path, because the board family profile ships in the same tree
    ../.
    ./nand.nix
  ];

  hardware = {
    allwinner.uBoot = mkDefault (
      if nand then pkgs.uboot-allwinner.uBootCHIPNand else pkgs.uboot-allwinner.uBootCHIP
    );
    deviceTree = {
      name = "sun5i-r8-chip.dtb";
      filter = "sun5i-r8-chip.dtb";
    };
    firmware = [ rtl8723bsFirmware ];
    graphics.package = mkOverride 900 mesa;
  };

  boot = {
    kernelParams = [ "fw_devlink=permissive" ];
    kernelModules = [ "g_ether" ];
    initrd.availableKernelModules = [
      "ehci_platform"
      "ohci_platform"
      "phy_sun4i_usb"
      "sd_mod"
      "uas"
      "usb_storage"
    ];
    extraModprobeConfig = ''
      options r8723bs rtw_power_mgnt=0 rtw_ips_mode=0 rtw_wifi_spec=1
    '';
  };

  systemd.network = {
    enable = true;
    networks."40-usb0" = {
      matchConfig.Name = "usb0";
      address = [ "169.254.127.1/16" ];
      networkConfig.DHCPServer = true;
      dhcpServerConfig = {
        PoolOffset = 32514;
        PoolSize = 1;
        EmitDNS = false;
        EmitRouter = false;
      };
    };
  };

  networking.firewall.interfaces.usb0 = {
    allowedTCPPorts = config.services.openssh.ports;
    allowedUDPPorts = [ 67 ];
  };

  networking.wireless.iwd = {
    enable = mkDefault true;
    settings.General.EnableNetworkConfiguration = mkDefault true;
  };

  networking.networkmanager.unmanaged = [ "usb0" ];

  networking.networkmanager.wifi = {
    macAddress = mkDefault "permanent";
    scanRandMacAddress = mkDefault false;
    powersave = mkDefault false;
  };

  services.logind.settings.Login = {
    HandlePowerKey = mkDefault "ignore";
    HandlePowerKeyLongPress = mkDefault "ignore";
  };

  services.journald.settings.Journal = {
    Storage = mkDefault "volatile";
    RuntimeMaxUse = mkDefault "16M";
  };

  boot.tmp.useTmpfs = mkDefault true;

  nix.optimise.automatic = mkOverride 900 false;

  services.fwupd.enable = mkOverride 900 false;

  services.speechd.enable = mkOverride 900 false;

  services.pipewire.enable = mkOverride 900 false;

  services.xserver.desktopManager.wallpaper.enable = mkDefault false;

  fonts = {
    enableDefaultPackages = mkOverride 900 false;
    packages = mkIf config.services.xserver.enable [ pkgs.dejavu_fonts ];
  };

  system.tools.nixos-generate-config.enable = mkDefault false;

  zramSwap.enable = mkDefault true;

  # The systemd module adds systemd-search-path.patch to systemd.package only,
  # so everything linking pkgs.systemd (dbus-broker, zram-generator, plymouth)
  # ships a second, unpatched copy. Patch pkgs.systemd for the target too and
  # hand the module the unpatched one, so both resolve to the same derivation.
  # Target set only: the build machine keeps the cached systemd.
  nixpkgs.overlays = [
    (
      _final: prev:
      optionalAttrs (prev.stdenv.hostPlatform.config == config.nixpkgs.hostPlatform.config) {
        systemd = prev.systemd.overrideAttrs (old: {
          patches = old.patches or [ ] ++ [ systemdSearchPath ];
        });
      }
    )
  ];
  systemd.package = pkgs.systemd.overrideAttrs (old: {
    patches = remove systemdSearchPath old.patches;
  });

  # Always cross-built and deployed remotely, nix never evaluates on device;
  # pinned input sources and nixpkgs would take hundreds of MiB of the NAND.
  system.extraDependencies = mkForce [ ];
  nixpkgs.flake.source = mkForce null;
  environment.etc."omnixiah/nixpkgs".enable = false;
}
