{
  pkgs,
  username,
  ...
}:

{
  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      package = pkgs.qemu_kvm;
      runAsRoot = false;
      swtpm.enable = true;
    };
  };

  programs.virt-manager.enable = true;

  environment.systemPackages = [ pkgs.qemu_kvm ];

  users.users.${username}.extraGroups = [
    "libvirtd"
    "kvm"
  ];
}
