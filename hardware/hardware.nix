{
  lib,
  machineSettings ? { },
  modulesPath,
  pkgs,
  username,
  ...
}:

let
  hardwareProfile = machineSettings.hardwareProfile or "generic";
  isUx3405ca = hardwareProfile == "ux3405ca";
  toggleTouchpad = pkgs.writeShellScript "toggle-touchpad" ''
    for dev in /sys/class/input/input*; do
      if grep -q "ASUP1206:00 093A:300D Touchpad" "$dev/name"; then
        echo "$1" > "$dev/inhibited"
      fi
    done
  '';
in
{
  imports = lib.optionals isUx3405ca [ (modulesPath + "/hardware/cpu/intel-npu.nix") ];

  assertions = [
    {
      assertion = builtins.elem hardwareProfile [
        "ux3405ca"
        "generic"
      ];
      message = "hosts/nixos/machine-settings.nix: hardwareProfile must be 'ux3405ca' or 'generic'.";
    }
  ];

  boot = {
    supportedFilesystems = [ "ntfs" ];
    kernelModules = [ "cdc_acm" ];
  }
  // lib.optionalAttrs isUx3405ca {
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

  hardware = lib.mkIf isUx3405ca {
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

  environment.systemPackages = [
    pkgs.mplab-x
    pkgs.xc8
  ] ++ lib.optionals isUx3405ca [ pkgs.asusctl ];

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
        ${lib.optionalString isUx3405ca ''
          # Disable the touchpad while a mouse receiver is connected.
          ACTION=="add", SUBSYSTEM=="usb", ENV{PRODUCT}=="46d/c53f/*", RUN+="${toggleTouchpad} 1"
          ACTION=="remove", SUBSYSTEM=="usb", ENV{PRODUCT}=="46d/c53f/*", RUN+="${toggleTouchpad} 0"
          ACTION=="add", SUBSYSTEM=="usb", ENV{PRODUCT}=="56e/140/*", RUN+="${toggleTouchpad} 1"
          ACTION=="remove", SUBSYSTEM=="usb", ENV{PRODUCT}=="56e/140/*", RUN+="${toggleTouchpad} 0"
        ''}

        # Use kyber for NVMe devices.
        ACTION=="add|change", KERNEL=="nvme*", ATTR{queue/scheduler}="kyber"

        # Arduino and USB serial devices.
        SUBSYSTEM=="tty", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0010", MODE="0660", GROUP="dialout", TAG+="uaccess", SYMLINK+="arduino_mega"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0042", MODE="0660", GROUP="dialout", TAG+="uaccess", SYMLINK+="arduino_mega"
        SUBSYSTEM=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="003e", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="1a86", ATTRS{idProduct}=="7523", MODE="0660", GROUP="dialout", TAG+="uaccess", SYMLINK+="arduino_clone"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6001", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", MODE:="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="1a86", MODE:="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="10c4", MODE:="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="303a", MODE:="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0069", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0369", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="006a", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="036a", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0043", MODE="0660", GROUP="dialout", TAG+="uaccess", SYMLINK+="arduino_uno"
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="0043", MODE="0660", GROUP="dialout", TAG+="uaccess"
      '';
    };
  }
  // lib.optionalAttrs isUx3405ca {
    asusd.enable = true;
  };

  users.users.${username}.extraGroups = [
    "dialout"
  ];
}
