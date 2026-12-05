{
  hostname = "nixos";
  username = "roe";
  hardwareProfile = "ux3405ca";
  ephemeralRoot = false;
  secureBoot = false;

  # Filled by `make setup` for the local machine.
  windowsDualBoot = true;
  windows = {
    uuid = "967E89EF7E89C907";
    mountPoint = "/mnt/windows";
  };
  windowsEfiDeviceHandle = "HD0b";
  rcloneMounts = null;
  sshAuthorizedKeys = [ ];
}
