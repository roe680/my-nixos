{
  lib,
  machineSettings ? { },
  modulesPath,
  pkgs,
  username,
  ...
}:

let
  hardwareProfile = machineSettings.hardwareProfile or "asus";
  isAsus = hardwareProfile == "asus";
  toggleTouchpad = pkgs.writeShellScript "toggle-touchpad" ''
    for dev in /sys/class/input/input*; do
      if grep -q "ASUP1206:00 093A:300D Touchpad" "$dev/name"; then
        echo "$1" > "$dev/inhibited"
      fi
    done
  '';
in
{
  imports = lib.optionals isAsus [ (modulesPath + "/hardware/cpu/intel-npu.nix") ];

  assertions = [
    {
      assertion = builtins.elem hardwareProfile [
        "asus"
        "generic"
      ];
      message = "machine-settings.nix: hardwareProfile must be 'asus' or 'generic'.";
    }
  ];

  boot = {
    supportedFilesystems = [ "ntfs" ];
    kernelModules = [ "cdc_acm" ];
  }
  // lib.optionalAttrs isAsus {
    initrd.kernelModules = [
      "nvme"
      "nct6775"
      "asus-nb-wmi"
      "asus-wmi"
    ];
    kernelParams = [
      "nvme_core.default_ps_max_latency_us=0"
      "pcie_aspm=off"
      "i915.force_probe=!7d51"
      "xe.force_probe=7d51"
      "asus_wmi.fnlock_default=1"
    ];
    extraModprobeConfig = "options usbhid mousepoll=1 kbpoll=1";
  };

  hardware = lib.mkIf isAsus {
    cpu.intel.npu.enable = true;
    graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [
        intel-media-driver
        vpl-gpu-rt
        mesa
        vulkan-loader
      ];
      extraPackages32 = with pkgs; [
        driversi686Linux.intel-media-driver
      ];
    };
  };

  environment.systemPackages = [ pkgs.mplab-x ] ++ lib.optionals isAsus [ pkgs.asusctl ];

  services = {
    power-profiles-daemon.enable = true;
    scx-loader = {
      enable = true;
      config.default_sched = "scx_bpfland";
    };
    udev = {
      packages = [
        pkgs.mplab-x-unwrapped
        pkgs.probe-rs-tools
      ];
      extraRules = ''
        ${lib.optionalString isAsus ''
          # Disable the touchpad while a mouse receiver is connected.
          ACTION=="add", SUBSYSTEM=="usb", ENV{PRODUCT}=="46d/c53f/*", RUN+="${toggleTouchpad} 1"
          ACTION=="remove", SUBSYSTEM=="usb", ENV{PRODUCT}=="46d/c53f/*", RUN+="${toggleTouchpad} 0"
          ACTION=="add", SUBSYSTEM=="usb", ENV{PRODUCT}=="56e/140/*", RUN+="${toggleTouchpad} 1"
          ACTION=="remove", SUBSYSTEM=="usb", ENV{PRODUCT}=="56e/140/*", RUN+="${toggleTouchpad} 0"
        ''}

        # Use kyber for NVMe devices.
        ACTION=="add|change", KERNEL=="nvme*", ATTR{queue/scheduler}="kyber"

        # Arduino and USB serial devices.
        SUBSYSTEM=="tty", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0010", MODE="0666", GROUP="dialout", SYMLINK+="arduino_mega"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0042", MODE="0666", GROUP="dialout", SYMLINK+="arduino_mega"
        SUBSYSTEM=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="003e", MODE="0666", GROUP="dialout"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="1a86", ATTRS{idProduct}=="7523", MODE="0666", GROUP="dialout", SYMLINK+="arduino_clone"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6001", MODE="0666", GROUP="dialout"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", MODE:="0666", GROUP="plugdev"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="1a86", MODE:="0666", GROUP="plugdev"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="10c4", MODE:="0666", GROUP="dialout"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="1a86", MODE:="0666", GROUP="dialout"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="303a", MODE:="0666", GROUP="dialout"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0069", MODE="0666", GROUP="dialout"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0369", MODE="0666", GROUP="dialout"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="006a", MODE="0666", GROUP="dialout"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="036a", MODE="0666", GROUP="dialout"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0043", MODE="0666", GROUP="dialout", SYMLINK+="arduino_uno"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0043", MODE="0666", GROUP="dialout"
      '';
    };
  }
  // lib.optionalAttrs isAsus {
    asusd.enable = true;
  };

  users.users.${username}.extraGroups = [
    "shared"
    "dialout"
  ];
}
