{ pkgs, ... }:
{
  home.file.".cargo/config.toml".text = ''
    [build]
rustc-wrapper = "sccache"

    [target.x86_64-unknown-linux-gnu]
linker = "cc"
rustflags = ["-C", "link-arg=-fuse-ld=mold"]

[target.x86_64-pc-windows-gnu]
linker = "x86_64-w64-mingw32-gcc"
  '';

  home.packages = with pkgs; [
    rustup
    rust-analyzer
    cargo-flamegraph
    cargo-binutils
    cargo-edit
    cargo-watch
    clang
    sccache
  ];

  programs.helix.languages = {
    language = [
      {
        name = "rust";
        auto-format = true;
        language-servers = [ "rust-analyzer" "copilot" ];
      }
    ];

    language-server.rust-analyzer = {
      command = "${pkgs.util-linux}/bin/taskset";
      args = [
        "-c"
        "0-15"
        "${pkgs.rust-analyzer}/bin/rust-analyzer"
      ];
      config = {
        lru = {
          capacity = 2048;
        };
      };
    };
  };
}
