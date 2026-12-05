{
  hostname = "nixos";
  username = "roe";
  hardwareProfile = "ux3405ca";
  ephemeralRoot = false;
  secureBoot = false;

  # Filled by `make setup` for the local machine.
  windowsDualBoot = true;
  windows = null;
  windowsEfiDeviceHandle = "HD0b";
  rcloneMounts = null;
  sshAuthorizedKeys = [ ];
}
