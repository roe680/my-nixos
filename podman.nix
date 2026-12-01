{ pkgs, ... }:

{
  # Rootless Podman with Docker CLI compatibility.
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    defaultNetwork.settings.dns_enabled = true;
  };

  environment.systemPackages = with pkgs; [
    lazydocker
    dive
    kubectl
    kubernetes-helm
    terraform
    awscli2
  ];
}
