# Btrfs 一時ルート（任意機能）

これは**新規 NixOS インストール向け**の実験的な構成です。現在起動しているインストール環境を一時ルート化するためのものではありません。
[INSTALLATION.md](./INSTALLATION.md) の手順に従い、新しいシステムの動作を確認するまでは、元のシステムとバックアップをそのまま残してください。

セットアップでは `/home` のコピーと、既存の `/etc/nixos` の保存を行えます。ただし、古い OS の残りのデータは意図的に移行しません。initrd と NixOS 設定の評価・ビルドは確認済みですが、実ディスク上での起動時の削除・置き換えは未検証です。

起動するたびに、ルートサブボリュームを `@root-blank` の内容から作り直します。この方式では、以下のすべてのサブボリュームが同一の Btrfs ファイルシステム上に存在する必要があります。

| サブボリューム | マウント先 | 用途 |
|---|---|---|
| `@root` | `/` | 起動のたびに作り直すルート |
| `@root-blank` | 直接はマウントしない | `/` の再作成に使う読み取り専用の基準 |
| `@home` | `/home` | ユーザーデータ |
| `@nix` | `/nix` | 起動時にも必要な Nix ストア |
| `@log` | `/var/log` | ログ |
| `@persist` | `/persist` | 永続化するシステム状態と `/etc/nixos` |
| `@snapshots` | `/.snapshots` | スナップショット保存先のみ |

`@snapshots` を作成しても、定期スナップショットやロールバックが有効になるわけではありません。起動時リセットはバックアップではありません。明示的に永続化していない `/` 以下のデータは、再起動時に削除されます。
設定では `/nix` と `/persist` を `neededForBoot` に指定しています。

## 自動セットアップ

サブボリュームの作成とマウントは、`make setup` または単独の `make btrfs-setup` で実行できます。これらのコマンドは**ディスクのパーティション作成やフォーマットを行いません**。あらかじめ既存の Btrfs ファイルシステムと FAT 形式の EFI System Partition を用意してください。

新しいマウントによって覆われる場所ではなく、インストーラー環境の一時的なチェックアウトから実行してください。GNU Make がない場合は `./scripts/btrfs_setup.py` を直接実行します。

```sh
git clone https://github.com/roe680/my-nixos.git /root/my-nixos
cd /root/my-nixos
make btrfs-setup
```

コマンドでは、既存の Btrfs パーティション、EFI パーティション、インストール先ルート、任意のマウント済み旧 Linux ルートを指定します。上記の 7 つのサブボリュームを作成し、`@root-blank` を読み取り専用に設定して、各サブボリュームを `/mnt/target` 以下へマウントします。`/home` を `@home` にコピーし、既存の `/etc/nixos` を
`/mnt/target/persist/etc/nixos-migration-backup` に保存します。コピー元は変更しません。

古い `/nix`、ログ、`/var/lib`、認証情報など、その他の OS 状態はコピーしません。また、現在のリポジトリを `/mnt/target/persist/etc/nixos` にコピーします。

通常の設定ウィザード中に `make setup` を実行しても、同じストレージ設定を行えます。`ephemeralRoot = true` を選択し、自動 Btrfs セットアップの確認に同意してください。このフローでは、マシン設定と、選択した場合は検出済みハードウェア設定も生成します。

`./scripts/btrfs_setup.py` を個別に実行した場合は、永続領域にコピーされたリポジトリへ移動して続行します。

```sh
cd /mnt/target/persist/etc/nixos
make setup
```

`ephemeralRoot = true` を選び、サブボリュームは既にマウント済みなので自動作成を拒否してください。ハードウェア設定を生成する場合は、マウントしたインストール先ルートとして `/mnt/target` を指定します。

flake が無効になっている NixOS インストーラー環境では、現在のシェルで次を実行して有効にします。

```sh
export NIX_CONFIG="experimental-features = nix-command flakes"
```

セットアップで選んだホスト名とユーザー名を確認し、インストール前にシステム全体をビルドせず評価します。

```sh
HOST=nixos
USERNAME=roe
nixos-rebuild dry-build --flake "/mnt/target/persist/etc/nixos#${HOST}" --option accept-flake-config true
nixos-install --root /mnt/target --flake "/mnt/target/persist/etc/nixos#${HOST}" --no-root-passwd --option accept-flake-config true
nixos-enter --root /mnt/target -c "passwd ${USERNAME}"
nixos-enter --root /mnt/target -c 'if [ ! -e /persist/etc/shadow ]; then install -D -m 0600 /etc/shadow /persist/etc/shadow; fi'
```

インストール前に dry-build の出力を確認してください。「will be built」に `linux-...` の derivation が表示された場合は、インストールを開始せず、キャッシュの設定と利用可能性を確認してください。`dry-build` はシステムをビルドしません。実際のビルドは `nixos-install` が行います。`accept-flake-config` オプションは、対話的な確認なしで flake のキャッシュ設定を許可します。

最後のコマンドは、新しいユーザーのパスワードハッシュを `@persist` にコピーします。これを行わないと、最初のルートリセットで `/etc/shadow` が削除され、パスワードが維持されません。既に永続化された shadow ファイルがある場合は上書きしません。実際のデータが入った `@persist` の内容をリポジトリへ追加しないでください。

マウント構成とインストール先を確認したら、次を実行します。

```sh
sync
umount -R /mnt
reboot
```

## 初回起動後の確認

各マウントが意図したサブボリュームを使用しているか確認します。

```sh
findmnt -T /
findmnt /home /nix /persist /var/log /.snapshots
systemctl --failed
```

削除しても問題のない使い捨てテスト環境でのみ、`sudo touch /root-reset-test` のように永続化されないファイルを作成して再起動し、そのファイルが消え、ホームディレクトリのデータが残ることを確認してください。必要なデータがあるシステムでは、このテストを実行しないでください。

使い捨て VM では、ユーザーのパスワードを `passwd` で変更し、次を実行して再起動した後、新しいパスワードでログインできることも確認してください。

```sh
nixos-rebuild switch --flake /etc/nixos#<hostname> --no-reexec --option accept-flake-config true
```

このパスワード変更・再ビルドの一連のテストは、まだ VM 上で検証されていません。

永続化対象のパスには `/var/lib`、`/etc/nixos`、`/etc/ssh`、`/etc/NetworkManager/system-connections`、`/etc/machine-id`、`/etc/shadow` が含まれます。また、起動の早い段階で `/persist` と `/nix` が必要です。永続化対象のパスを変更する場合は、`impermanence.nix` を確認してください。
