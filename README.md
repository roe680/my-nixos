# NixOS 設定

再利用可能な Home Manager モジュールとプロジェクトテンプレートを含む、`x86_64-linux` 向けの個人用 NixOS / Home Manager 設定です。

## 主な機能

- デスクトップ、開発環境、ゲーム、オーディオ、ハードウェアの宣言的な設定。
- 新規インストール向けの、任意で有効化できる Btrfs 一時ルート。
- 既に Steam / Proton 環境へインストールされている DMMGamePlayer 用 URI ハンドラー。
- ローカルにマウントした Windows インストールからスピーカー調整データを読み取り、EasyEffects プリセットへ変換する補助ツール。

DMM 用ヘルパーは DMMGamePlayer 自体を同梱・インストールしません。起動中のプロセスを検出し、`/proc` から Wine 環境を読み取り、Steam Linux Runtime 経由で URI を転送します。

スピーカー用ヘルパーは Windows ドライバーや調整データを同梱しません。マウント済みの Windows インストールにあるファイルを対象に、固定したバージョンの
[`speaker-tuning-to-easyeffects`](https://github.com/antoinecellerier/speaker-tuning-to-easyeffects)
変換ツールを実行します。NixOS 以外で使う場合は、同プロジェクトの単独実行用 `dolby_to_easyeffects.py` を使い、Python の依存関係を別途インストールしてください。

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install numpy scipy rich rich-argparse argcomplete
git clone --depth 1 --branch v2026.11.1 \
  https://github.com/antoinecellerier/speaker-tuning-to-easyeffects.git
python speaker-tuning-to-easyeffects/dolby_to_easyeffects.py \
  --windows /mnt/windows/Windows --autoload
```

実行前に、上流プロジェクトで最新の依存関係と使い方を確認してください。

## 再利用可能な Home Manager モジュール

この flake は `homeManagerModules.dmmgameplayer` と
`homeManagerModules.speaker-tuning` を公開しています。このリポジトリを flake input として追加し、対象ユーザーの Home Manager 設定でモジュールを読み込んでください。

```nix
{
  inputs.my-nixos.url = "github:roe680/my-nixos";
}
```

```nix
# NixOS flake の outputs 内
home-manager.users.alice = {
  imports = [
    inputs.my-nixos.homeManagerModules.dmmgameplayer
    inputs.my-nixos.homeManagerModules.speaker-tuning
  ];

  programs.speaker-tuning-setup.windowsRoot = "/mnt/windows/Windows";
};
```

スピーカーモジュールの `windowsRoot` オプションには、マウントした Windows ディレクトリを指定できます。引数なしで `speaker-tuning-setup` を実行すると、このディレクトリを使用して EasyEffects の自動読み込みを有効にします。引数を指定した場合は、上流の変換ツールへそのまま渡します。

## リポジトリ構成

| パス | 役割 |
|---|---|
| `modules/` | 再利用可能な NixOS / Home Manager モジュール |
| `users/roe/home/` | このユーザー向けの Home Manager 設定 |
| `hardware/` | 検出したハードウェア設定と機種固有モジュール |
| `hosts/nixos/` | ホストのエントリーポイントとマシン設定 |
| `scripts/` | セットアップおよび単独実行用スクリプト |
| `templates/` | Nix 開発シェルとプロジェクトテンプレート |
| `INSTALLATION.md` | 新しいマシンへのインストール手順 |
| `BTRFS-EPHEMERAL.md` | 任意の一時ルート機能の導入手順 |

ホスト設定と検出済みハードウェア設定は、メンテナーが使用する UX3405CA 専用です。別のマシンでこの flake を使う場合は内容を確認し、`./scripts/nixos_setup.py` を実行してください。ディスク識別子や Windows EFI ハンドルを流用しないでください。

`users/roe/home/` 以下にはユーザー固有の既定値が含まれます。別のアカウントで適用する場合は確認してください。再利用可能な設定は `modules/` 以下に置き、NixOS 用と Home Manager 用に分けています。

## セットアップと安全上の注意

まず [SETUP.md](./SETUP.md)、または完全な
[インストールガイド](./INSTALLATION.md)を参照してください。`./scripts/nixos_setup.py` はディスクのパーティション作成やフォーマットを行いません。既存の Btrfs ファイルシステム上に一時ルート用サブボリュームを作成することはできます。この機能は実験的で、新規インストールのみを対象としています。実ディスクでの起動動作は未検証です。

ローカルに取り出した Windows ドライバーと生成した調整データをコミットしないでください。`speaker-tuning-local/` と `speaker-tuning-output/` は Git の追跡対象外です。このリポジトリは [MIT License](./LICENSE) で公開しています。
