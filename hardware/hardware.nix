{
  lib,
  machineSettings ? { },
  modulesPath,
  inputs,
  pkgs,
  username,
  ...
}:

let
  hardwareProfile = machineSettings.hardwareProfile or "generic";
  isX86_64 = pkgs.stdenv.hostPlatform.isx86_64;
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
  imports = lib.optionals isUx3405ca [
    (modulesPath + "/hardware/cpu/intel-npu.nix")
    (inputs.nixos-hardware + "/common/pc/laptop")
    (inputs.nixos-hardware + "/common/pc/ssd")
  ];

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
    kernel.sysctl = lib.optionalAttrs isX86_64 {
      "net.core.netdev_max_backlog" = 4096;
      "vm.dirty_background_ratio" = 3;
      "vm.dirty_ratio" = 10;
      "vm.page-cluster" = 1;
      "vm.swappiness" = 100;
      "vm.vfs_cache_pressure" = 50;
    };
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

  hardware =
    (lib.optionalAttrs isUx3405ca {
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
    })
    // (lib.optionalAttrs (builtins.pathExists ./facter.json) {
      facter.reportPath = ./facter.json;
    });

  environment.systemPackages = [
    pkgs.mplab-x
    pkgs.xc8
  ] ++ lib.optionals isUx3405ca [ pkgs.asusctl ];

  services = {
    power-profiles-daemon.enable = true;
    scx-loader = lib.mkIf isX86_64 {
      enable = true;
      schedsPackages = [ pkgs.scx.rustscheds ];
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

        # Use schedulers matched to the storage device type.
        ACTION=="add|change", KERNEL=="sd[a-z]*", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="bfq"
        ACTION=="add|change", KERNEL=="sd[a-z]*|mmcblk[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"
        ACTION=="add|change", KERNEL=="nvme[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="kyber"

        # Bound dirty-page writeback on removable and slower external storage.
        ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ATTR{removable}=="1", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="268435456"
        ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", KERNEL=="sd[a-z]*", ATTR{queue/rotational}=="1", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="268435456"
        ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", KERNEL=="mmcblk[0-9]*", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="268435456"
        ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ENV{ID_BUS}=="usb", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="16777216"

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
