{ pkgs, config, ... }:

{
  environment.systemPackages = with pkgs; [
    (wrapOBS {
      plugins = with obs-studio-plugins; [
        wlrobs # Wayland画面キャプチャ
        obs-pipewire-audio-capture
      ];
    })
    pavucontrol
    alsa-utils
  ];
  # 2. カーネルモジュールの設定
  boot = {
    extraModulePackages = with config.boot.kernelPackages; [ v4l2loopback ];
    kernelModules = [ "v4l2loopback" ];
    extraModprobeConfig = ''
      options v4l2loopback exclusive_caps=1 card_label="OBS Virtual Camera"
    '';
  };
  # 1. OBSのインストールと仮想カメラの有効化
  programs.obs-studio = {
    enable = true;
    enableVirtualCamera = true; # これだけで必要なモジュールが自動設定されます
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
