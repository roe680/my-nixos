{
  hostname = "nixos";
  username = "roe";
  hardwareProfile = "asus";
  ephemeralRoot = false;

  # Filled by `make setup` for the local machine.
  windows = null;
  windowsEfiDeviceHandle = "HD0b";
  rcloneMounts = null;
  sshAuthorizedKeys = [ ];
}
