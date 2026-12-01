# このリポジトリから新しいPCへNixOSをインストールする

この手順は、公式NixOSインストーラーUSBから、このリポジトリのflakeを使って新しいx86_64 UEFI PCをセットアップするためのものです。独自ISOの作成やディスクの自動パーティション機能はありません。特にディスク消去、既存Windows領域の変更、Btrfsサブボリューム作成は手動です。

## 0. 実機テストの安全性

- 現在のPCは `ephemeralRoot = false`、`/` はBtrfsの `@` です。この設定のまま通常の `nixos-rebuild test` / `switch` を行っても、今回追加したルートリセット処理は動きません。
- `ephemeralRoot = true` は別のBtrfs構成（`@root` など）を要求し、条件が揃わない構成は評価時に拒否します。**現在のインストールで有効化して再起動しないでください。**
- ルートリセットはNix評価とinitrdのビルドまで確認済みですが、実ディスクからの起動・リセットはまだ実機テストしていません。初回の実験はVMまたは消去してよい別ディスクで行い、通常使用中のOSや唯一のWindows環境では試さないでください。
- 既存インストールで設定全体を確認するなら、リポジトリで次を実行します（`HOST` は `make setup` で選んだhostname）。ディスク操作はしませんが、`test` は実行中のシステム設定を一時的に切り替えます。

  ```sh
  HOST=nixos
  nixos-rebuild dry-build --flake ".#${HOST}"
  nixos-rebuild test --flake ".#${HOST}"
  ```

## 1. インストール前に決めておく情報

| 情報 | どこで確認・決定するか |
|---|---|
| ホスト名、ログイン名 | 自分で決める。`make setup` で入力 |
| ASUS / genericプロファイル | ASUS自動候補はメーカー名による判定で、機種一致の保証ではない。下記「ハードウェアプロファイル」を参照 |
| インストール先ディスク、パーティション | UEFI/Windowsを確認してから決定。`make setup` は作成・削除しない |
| LinuxのESP（EFI System Partition） | ESPのデバイスとUUID。通常は `/boot` にマウント |
| WindowsのEFIハンドル | Windowsが別ESPにある場合、対象PCのUEFI Shellで確認。`HD0b` は現在のPCで確認済みの値であり、他PCには流用しない |
| Windows NTFS UUIDとマウント先 | Windows領域をLinuxからマウントする場合だけ必要。例 `/mnt/windows` |
| SSH公開鍵 | リモートログインに使う場合。秘密鍵ではなく `.pub` ファイル |
| rclone remote名とホーム内パス | remote認証はインストール後に `make rclone-setup` で実施 |
| Btrfsルートリセット | 新規インストールでのみ選択。通常は `false` のままでよい |

インストーラーを起動する前に、必要なデータとWindowsのBitLocker回復キーを別の場所へバックアップしてください。既存のWindowsとデュアルブートする場合は、Windowsの回復キーと起動確認を済ませるまでEFI・VMD・パーティション設定を変更しないでください。

Windows領域をNixOSから読み書きするなら、Windowsの高速スタートアップを無効にして完全シャットダウンし、NTFSが休止・dirty状態でないことを確認します。BitLockerで暗号化されたWindows領域は、通常のNTFSマウント設定だけでは読めません。

## 2. BIOS / UEFI

BIOS画面の名前や項目は機種・ファームウェア版で異なります。以下は確認項目であり、すべてを無条件に変更する指示ではありません。

### NixOS起動に必要な項目

- **Boot mode: UEFI**。この構成はsystemd-bootを使うため、CSM / Legacy bootは無効にします。
- **USB bootを許可**し、インストーラーUSBのUEFIエントリーから起動します。
- **Secure Bootはインストール時に無効**にします。このリポジトリにはSecure Boot用の署名・キー登録設定がなく、公式NixOSインストール媒体も未署名です。鍵を消去・初期化する操作はしないでください。
- インストール中はFast Bootを無効にするとUSBやUEFI Shellを選びやすくなります。必要ならセットアップ後に戻せます。
- Intel VT-x / VT-d（仮想化機能）はVMDとは別物です。VMやIOMMUを使うなら有効のままにします。通常、NixOSインストールのために無効化する必要はありません。

### Intel VMDについて

思い出されている「IntelのVHSのような名前」は、ストレージ関連の **Intel VMD（Volume Management Device）** の可能性が高いです。ただし、UX3405CAの公開マニュアルから、全ファームウェア版で同一のVMDメニューがあることや正確なメニュー位置までは確認できません。BIOSに `VMD` / `Intel RST` / `RAID` の項目があれば、現在の値を記録してください。

- インストーラーからNVMe SSDが見えているなら、VMDを変更する必要はありません。LinuxカーネルにはVMDドライバーがあります。VMDは「Linuxでは使えない機能」ではありません。
- SSDが見えない場合は、まずUEFIのストレージ設定とLinux側の検出結果を確認します。VMDを無効化するか、ドライバーを使うかは実機とWindowsの構成を見て決めてください。
- **既存WindowsがVMD/RST経由で起動している状態で、準備なしにVMD/RSTを切り替えないでください。** Windowsが起動しなくなったりBitLocker回復キーを要求したりする可能性があります。Windowsを残すなら回復キーを確保し、現在の設定でWindowsが起動することを確認してから作業します。
- このリポジトリの現在の生成済みhardware configには `vmd` が明示されていません。これは今のPCの状態を反映したものです。別PCでは、そのPCで生成したhardware configと実際のNVMe検出を確認してください。

## 3. 公式インストーラーUSBとハードウェア確認

公式NixOS ISOをUSBへ書き込み、UEFIモードで起動します。インストーラーからネットワーク接続できることを確認してください。このflakeはx86_64向けで、flake取得・大きなパッケージのダウンロードにもネットワークが必要です。

インストーラーのrootシェルで、まず対象を**読み取り専用で確認**します。

```sh
test -d /sys/firmware/efi && echo "UEFI boot" || echo "Legacy boot: reboot and select the UEFI USB entry"
lsblk -e7 -o NAME,PATH,SIZE,TYPE,FSTYPE,PARTTYPE,PARTUUID,UUID,MOUNTPOINTS
blkid
efibootmgr -v
lspci -nnk | grep -iA4 -E 'VMD|Non-Volatile|NVMe'
```

`lsblk` の容量・型・UUIDを見て対象ディスクを特定します。`/dev/nvme0n1` などの名前やディスク順はPCごとに変わるので、既存環境のUUID・`/dev` 名を新PCへコピーしないでください。`efibootmgr -v` のWindows Boot ManagerエントリーとESPのPARTUUIDも記録します。

### WindowsのEFIを起動メニューに出す

- WindowsとNixOSが**同じESP**を使う場合、systemd-bootは `EFI/Microsoft/Boot/bootmgfw.efi` を自動検出できます。
- ESPが別の場合、systemd-boot単体は別ESPのEFI実行ファイルを直接読み込めません。この構成はEDK2 UEFI Shell経由の起動項目を用意しています。
- 対象PCの起動メニューから **EDK2 UEFI Shell** を起動し、`map -c` で表示されるハンドルからWindows ESPを探します。候補のハンドルに移動して `ls EFI\Microsoft\Boot` を確認し、`bootmgfw.efi` があることを確かめます。必要ならそのファイルを直接起動し、Windowsまで到達するかテストします。
- ハンドル名の例は `HD0c3` などで、ファームウェアのマッピングに依存します。`HD0b` は現在のPCで確認済みの値ですが、別PCでは必ずそのPC上で確認してください。`lsblk` のディスク番号やパーティション番号から機械的に作る値ではありません。

Windows Boot Managerが別ESPにある場合は、`make setup` のWindows情報入力で、そのPCで確認したEFIハンドルを指定します。Windows NTFS領域をマウントしないためUUIDを空欄にすると、現行setupスクリプトではハンドル入力も省略されます。Windowsの起動項目だけ必要でNTFSをマウントしない構成では、セットアップ後に `machine-settings.nix` を確認してください。

## 4. パーティション計画

このリポジトリや `make setup` はパーティションを作りません。GUIパーティションツール、または理解しているパーティション管理ツールで手動作成します。

### 新品の空ディスクを使う場合

基本案はGPTです。

| パーティション | 目安 | 用途 |
|---|---:|---|
| EFI System Partition | 1 GiB程度、FAT32 | Linuxの `/boot`。systemd-bootと世代を保存 |
| Linux領域 | 残り、Btrfs | `/` とBtrfsサブボリューム |
| Swap | 任意 | 必要なら専用パーティション。休止状態には十分な容量が必要 |

ESPのGPT type GUIDは `c12a7328-f81f-11d2-ba4b-00a0c93ec93b` です。ESPをWindowsと共有する設計も可能ですが、容量不足やWindows側の扱いに注意してください。新規ディスクで十分な容量を確保できるならLinux用ESPを別にする方が確認しやすいです。

### Windowsを残す場合

WindowsのパーティションやESPをフォーマットしないでください。Windowsのディスク管理で領域を縮小して未割り当て領域を用意し、その範囲だけをLinux用に使います。ESPを共有するか別にするかを先に決め、別ESPなら上記UEFI Shell確認も行います。VMD/RST設定もWindows起動確認前に変更しません。

**フォーマット前に必ず `lsblk` でデバイス名・サイズ・既存ファイルシステムを再確認してください。** 次のコマンド例の `/dev/<...>` は説明用です。実デバイスを確認せずに置換・実行しないでください。

## 5. Btrfsを用意してマウントする

以下の `REPLACE_WITH_..._PARTUUID` は、パーティション作成後に `lsblk` / `blkid` で確認したPARTUUIDに置き換えます。PARTUUIDはフォーマット前から存在するため、`mkfs` とマウントの両方で使えます。`mkfs` は対象を消去するので、新規作成した領域だけに実行してください。

### A. 通常の永続ルート（推奨の初回導入）

このリポジトリの現在の通常構成に近いレイアウトです。起動時に `/` はリセットされません。

```sh
BTRFS_PART=/dev/disk/by-partuuid/REPLACE_WITH_BTRFS_PARTUUID
ESP_PART=/dev/disk/by-partuuid/REPLACE_WITH_ESP_PARTUUID
mkfs.btrfs -L NIXOS "$BTRFS_PART"
mkfs.fat -F 32 -n NIXBOOT "$ESP_PART"

mkdir -p /mnt/top /mnt
mount -o subvolid=5 "$BTRFS_PART" /mnt/top
btrfs subvolume create /mnt/top/@
btrfs subvolume create /mnt/top/@home
umount /mnt/top

mount -o subvol=@,compress=zstd,noatime "$BTRFS_PART" /mnt
mkdir -p /mnt/home /mnt/boot
mount -o subvol=@home,compress=zstd,noatime "$BTRFS_PART" /mnt/home
mount "$ESP_PART" /mnt/boot
```

既存のWindows ESPを使う場合は、そこに `mkfs.fat` を実行してはいけません。

### B. opt-inの起動時ルートリセット（実験・新規インストール専用）

`make setup` で `ephemeralRoot = true` を選ぶ場合だけ使います。すべて同じBtrfs領域上に次のサブボリュームが必要です。

| サブボリューム | マウント先 | 役割 |
|---|---|---|
| `@root` | `/` | 毎回リセットされるシステムルート |
| `@root-blank` | 直接マウントしない | ルート再生成の読み取り専用ベース |
| `@home` | `/home` | ユーザーデータ |
| `@nix` | `/nix` | Nix store。ブートに必須 |
| `@log` | `/var/log` | ログ |
| `@persist` | `/persist` | `/var/lib`、設定、パスワード等 |
| `@snapshots` | `/.snapshots` | スナップショット置き場。自動スナップショット機能は別途必要 |

`@root-blank` は空に近い状態で、マウント先として必要なディレクトリだけを持たせます。起動のたびに既存の `@root` は削除・置換されます。次の手順は既存データを移行する手順ではありません。

```sh
BTRFS_PART=/dev/disk/by-partuuid/REPLACE_WITH_BTRFS_PARTUUID
ESP_PART=/dev/disk/by-partuuid/REPLACE_WITH_ESP_PARTUUID
mkfs.btrfs -L NIXOS "$BTRFS_PART"
mkfs.fat -F 32 -n NIXBOOT "$ESP_PART"

mkdir -p /mnt/top /mnt/target
mount -o subvolid=5 "$BTRFS_PART" /mnt/top
for subvol in @root @root-blank @home @nix @log @persist @snapshots; do
  btrfs subvolume create "/mnt/top/$subvol"
done

mkdir -p /mnt/top/@root-blank/boot /mnt/top/@root-blank/home \
  /mnt/top/@root-blank/nix /mnt/top/@root-blank/persist \
  /mnt/top/@root-blank/.snapshots /mnt/top/@root-blank/var/log \
  /mnt/top/@root-blank/var/lib /mnt/top/@root-blank/etc/nixos \
  /mnt/top/@root-blank/etc/ssh \
  /mnt/top/@root-blank/etc/NetworkManager/system-connections
btrfs property set -ts /mnt/top/@root-blank ro true

mount -o subvol=@root,compress=zstd,noatime "$BTRFS_PART" /mnt/target
mkdir -p /mnt/target/boot /mnt/target/home /mnt/target/nix \
  /mnt/target/persist /mnt/target/.snapshots /mnt/target/var/log
mount -o subvol=@home,compress=zstd,noatime "$BTRFS_PART" /mnt/target/home
mount -o subvol=@nix,compress=zstd,noatime "$BTRFS_PART" /mnt/target/nix
mount -o subvol=@log,compress=zstd,noatime "$BTRFS_PART" /mnt/target/var/log
mount -o subvol=@persist,compress=zstd,noatime "$BTRFS_PART" /mnt/target/persist
mount -o subvol=@snapshots,compress=zstd,noatime "$BTRFS_PART" /mnt/target/.snapshots
mount "$ESP_PART" /mnt/target/boot
mkdir -p /mnt/target/persist/etc/nixos
```

`@root-blank` が消えていたり、マウント指定が違う場合は設定の評価または起動を止めます。起動後にルート上へ置いた未永続化データは消えます。`/home` と `/var/lib` などの指定済み領域だけが残る設計です。

## 6. リポジトリを置き、`make setup` を実行する

通常ルートではリポジトリを `/mnt/etc/nixos` に置きます。ephemeral rootでは、初回起動後も設定を残せるよう、必ず永続領域に置きます。

```sh
# 通常ルートの場合
mkdir -p /mnt/etc/nixos
git clone https://github.com/roe680/my-nixos.git /mnt/etc/nixos
cd /mnt/etc/nixos
make setup
```

```sh
# ephemeral rootの場合（@persistを/mnt/target/persistにマウント済み）
git clone https://github.com/roe680/my-nixos.git /mnt/target/persist/etc/nixos
cd /mnt/target/persist/etc/nixos
make setup
```

`make setup` では以下を入力します。

1. hostname、username
2. hardware profile（ASUSかgeneric）
3. ルートリセットを使うか（初回は通常 `n`。使う場合は先に上記Btrfs構成を完成させる）
4. SSH公開鍵（任意）
5. Windows NTFS UUID、マウント先（任意）
6. 別ESPのWindowsを起動する場合、そのPCで確認したUEFI Shell handle
7. rclone remote名とホーム内マウント先（任意。認証はインストール後）
8. hardware configを生成するか。`y` の場合、通常は `/mnt`、ephemeral rootなら `/mnt/target` を指定

setupは、指定したrootが正確なマウントポイントか確認し、`nixos-generate-config --root <target> --dir <temporary-dir>` で検出したファイルをNix構文チェックしてから、リポジトリの `hardware-configuration.nix` に置きます。既存ファイルはバックアップされます。**検出結果はマウント済みの状態に依存する**ため、`/boot`、`/home`、`/nix` などを先に正しい場所へマウントしてください。

`hardware-configuration.nix` は自動検出されるファイルシステム、swap、initrd向けデバイス情報などです。手動で設定したASUS用kernel paramsやドライバーはここに移さず、`hardware.nix` に残します。`make setup` は `hardware.nix` を上書きしません。

### hardware profileの注意

`make setup` のASUS自動候補はDMIのメーカー名による判定で、正確な機種までは判定しません。このリポジトリのASUS profileには `i915.force_probe` / `xe.force_probe` など現行機種を前提にした設定があります。同じ機種であることを確認できないASUS PCでは、まず `generic` を選ぶか、ASUS固有行を個別に監査してください。genericでも共通の開発環境やMPLAB Xなどは設定されます。

### hardware configを単独で出力したい場合

`nixos-generate-config --show-hardware-config` はファイルを作らず標準出力に表示します。`--dir` は通常の設定ファイル出力先を変えるオプションです。`--no-filesystems` はBtrfsだけでなく**すべての**ファイルシステム・swap設定を省略します。どの方法でも、デバイス検出自体に権限が必要な場合があります。現行PCではroot権限なしだとBtrfsのサブボリューム検出で失敗しました。インストーラー上のrootシェルで実行するか、setupスクリプトに生成させてください。

## 7. 評価してインストールする

生成されたhardware config、hostname、subvolume、ESPを確認します。通常ルートの場合:

```sh
HOST=nixos
USERNAME=roe
nix build --no-link "/mnt/etc/nixos#nixosConfigurations.${HOST}.config.system.build.toplevel"
nixos-install --root /mnt --flake "/mnt/etc/nixos#${HOST}" --no-root-passwd
nixos-enter --root /mnt -c "passwd ${USERNAME}"
```

ephemeral rootの場合:

```sh
HOST=nixos
USERNAME=roe
nix build --no-link "/mnt/target/persist/etc/nixos#nixosConfigurations.${HOST}.config.system.build.toplevel"
nixos-install --root /mnt/target --flake "/mnt/target/persist/etc/nixos#${HOST}" --no-root-passwd
nixos-enter --root /mnt/target -c "passwd ${USERNAME}"
nixos-enter --root /mnt/target -c 'if [ ! -e /persist/etc/shadow ]; then install -D -m 0600 /etc/shadow /persist/etc/shadow; fi'
```

ephemeral rootの最後のコマンドは重要です。作成したユーザーのパスワードハッシュを `@persist` に保存し、初回起動で `/etc/shadow` がルートリセットに消されないようにします。すでに永続化ファイルが存在する場合は上書きしません。この構成では `/etc/shadow` と `/etc/machine-id`、`/etc/nixos`、SSH鍵、NetworkManager接続、`/var/lib` を永続化します。`@persist` に置いた実データはリポジトリへコミットしないでください。

`HOST` と `USERNAME` は `make setup` で選んだ値に変更し、実行前にコマンドを読み直してください。インストール完了後:

```sh
sync
umount -R /mnt
reboot
```

ephemeral rootで `/mnt/target` を使った場合も、アンマウント対象は `/mnt` 全体です。

## 8. 初回起動後の確認

まずNixOSの世代メニューから通常のNixOSエントリーを起動し、次を確認します。

```sh
bootctl status
bootctl list
findmnt -T /
findmnt /boot
lsblk -f
systemctl --failed
```

Windowsを残した場合はWindowsエントリーも起動確認します。別ESPの場合、設定したUEFI Shell handleがそのPCで正しいこと、`bootmgfw.efi` が存在することを再確認します。

ephemeral rootでは、まず `findmnt -T /`, `/home`, `/nix`, `/persist`, `/var/log`, `/.snapshots` が意図したBtrfs subvolumeを指していることを確認します。その後、未永続化のテストファイルを作って再起動し、消えるものと残るものを確認します。たとえば `sudo touch /root-reset-test` で作ったファイルは消え、ホーム内のファイルは残る想定です。**このテストはセットアップ直後の専用環境だけで行ってください。**

`@snapshots` は保存先を用意するだけで、snapper等の定期スナップショットや自動ロールバックは設定していません。root reset自体もバックアップの代わりにはなりません。

## 9. インストール後に手動で行うこと

- ローカルユーザーのログインとsudoを確認する。
- `make rclone-setup` を実行して各remoteへ認証する。
- 必要なら `gh auth login`、Steam、1Passwordなどのアカウントへログインする。
- Ollamaモデルは必要なものだけ個別にダウンロードする。
- DMM URI handlerは宣言的に設定済みですが、Steam上でDMMGamePlayerを起動してから実際のブラウザ連携を確認する。
- EasyEffectsはセッションでバックグラウンド起動します。ASUS speaker tuning presetは新しいWindowsドライバー領域から必要に応じて `make speaker-tuning-setup` で生成します。

## 参考資料

- [NixOS Installation Guide](https://wiki.nixos.org/wiki/NixOS_Installation_Guide) — インストーラー、UEFI、Secure Boot
- [NixOS Dual Booting with Windows](https://wiki.nixos.org/wiki/Dual_Booting_NixOS_and_Windows) — 同一ESPでの自動検出、別ESPでのEDK2 Shellと `map -c`
- [NixOS Secure Boot](https://wiki.nixos.org/wiki/Secure_Boot) — Secure Boot構成
- [ASUS UX3405CA manuals](https://www.asus.com/ie/supportonly/ux3405ca/helpdesk_manual/) — 機種固有のユーザーマニュアル。BIOS項目はファームウェア版に依存
- [Linux kernel VMD driver](https://github.com/torvalds/linux/blob/master/drivers/pci/controller/vmd.c) — LinuxにはIntel VMDドライバーがある
- [Microsoft BitLocker recovery overview](https://learn.microsoft.com/en-us/windows/security/operating-system-security/data-protection/bitlocker/recovery-overview) — ファームウェア・ブート状態変化時の回復キー
