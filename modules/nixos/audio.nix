{ pkgs, config, ... }:

{
  environment.systemPackages = with pkgs; [
    pavucontrol
    alsa-utils
  ];

  # boot.kernelPackages は core.nix 側の定義と重複するため削除
  boot = {
    kernelModules = [ "v4l2loopback" ];
    extraModprobeConfig = ''
      options v4l2loopback exclusive_caps=1 card_label="OBS Virtual Camera"
    '';
  };

  programs.obs-studio = {
    enable = true;
    enableVirtualCamera = true;
    plugins = with pkgs.obs-studio-plugins; [
      wlrobs # Wayland画面キャプチャ
      obs-pipewire-audio-capture
    ];
  };

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
    extraConfig.pipewire."10-audio-quality" = {
      "context.properties" = {
        "default.clock.rate" = 48000;
      };
    };
  };

  security.rtkit.enable = true;
}
