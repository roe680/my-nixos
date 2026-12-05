{ lib, machineSettings ? { }, pkgs, ... }:

let
  hardwareProfile = machineSettings.hardwareProfile or "generic";
  isX86_64 = pkgs.stdenv.hostPlatform.isx86_64;
  isUx3405ca = hardwareProfile == "ux3405ca";
in
{
  # Personal kernel and VM tuning.
  boot = {
    kernel.sysctl = lib.optionalAttrs isX86_64 {
      "net.core.netdev_max_backlog" = 4096;
      "vm.dirty_background_ratio" = 3;
      "vm.dirty_ratio" = 10;
      "vm.page-cluster" = 1;
      "vm.swappiness" = 100;
      "vm.vfs_cache_pressure" = 50;
    };

    # Device-specific tuning remains conditional so this module can be reused
    # on another machine without applying UX3405CA-only kernel parameters.
    kernelParams = lib.optionals isUx3405ca [
      "nvme_core.default_ps_max_latency_us=0"
      "pcie_aspm=off"
      "i915.force_probe=!7d51"
      "xe.force_probe=7d51"
      "asus_wmi.fnlock_default=1"
    ];

    extraModprobeConfig = lib.optionalString isUx3405ca
      "options usbhid mousepoll=1 kbpoll=1";
  };

  # Personal power and scheduler policy.
  services = {
    power-profiles-daemon.enable = true;
    scx-loader = lib.mkIf isX86_64 {
      enable = true;
      schedsPackages = [ pkgs.scx.rustscheds ];
      config.default_sched = "scx_bpfland";
    };

    # Keep storage queue and dirty-page policy separate from device discovery.
    udev.extraRules = ''
      ACTION=="add|change", KERNEL=="sd[a-z]*", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="bfq"
      ACTION=="add|change", KERNEL=="sd[a-z]*|mmcblk[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"
      ACTION=="add|change", KERNEL=="nvme[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="kyber"

      ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ATTR{removable}=="1", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="268435456"
      ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", KERNEL=="sd[a-z]*", ATTR{queue/rotational}=="1", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="268435456"
      ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", KERNEL=="mmcblk[0-9]*", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="268435456"
      ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ENV{ID_BUS}=="usb", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="16777216"
    '';
  };
}
