{
  hostname = "nixos";
  username = "roe";
  hardwareProfile = "ux3405ca";
  ephemeralRoot = false;
  secureBoot = false;

  # Filled by `make setup` for the local machine.
  windows = null;
  windowsEfiDeviceHandle = "HD0b";
  rcloneMounts = null;
  sshAuthorizedKeys = [ ];
}
