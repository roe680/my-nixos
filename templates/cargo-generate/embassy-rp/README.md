# {{project-name}}

Embassy starter for `{{chip}}`.

From the `my-nixos` repository root, enter the RP development shell and generate
a project:

```sh
nix develop ./templates#rp
cargo generate --path ./templates/cargo-generate/embassy-rp --name my-firmware
```

The template selects the Rust target, Embassy chip feature, linker memory layout,
and probe-rs chip name based on the selected chip. Connect a compatible SWD probe
and run:

```sh
cargo run --release
```

The sample toggles GPIO 25. Check your board's pinout before connecting hardware.
