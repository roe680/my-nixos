{ pkgs, config, ... }:

{
  environment.systemPackages = with pkgs; [
    pavucontrol
    alsa-utils
  ];

  # キャッシュヒットしやすい標準カーネル（または現在の Nixpkgs の既定カーネル）へ戻し、
  # 7.3.7 系のローカルビルドを回避する
  boot = {
    kernelPackages = pkgs.linuxPackages;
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
