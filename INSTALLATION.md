# このリポジトリから新しいPCへNixOSをインストールする

この手順は、公式NixOSインストーラーUSBから、このリポジトリのflakeを使って新しいx86_64 UEFI PCをセットアップするためのものです。独自ISOの作成やパーティション作成・フォーマットは行いません。ephemeral rootを選ぶ場合、既存Btrfs上のサブボリューム作成とマウントはセットアップコマンドで自動化できます。

## 手順の全体像

1. BitLocker回復キーと必要なデータをバックアップし、BIOS/UEFIと対象ディスクを確認します。
2. パーティション作成・フォーマットは手動で行います。Windowsを残す場合は既存領域を変更しません。
3. 通常ルートは手動でBtrfsサブボリュームを用意します。ephemeral rootは既存Btrfs/ESPを指定して `make setup` でサブボリューム作成・マウントできます。
4. 設定を生成してインストールし、初回起動後にWindowsとNixOSの両方を確認します。

`make setup` はパーティションの作成・フォーマットはしません。自動Btrfs setupでは新しいサブボリュームを作り、選択した旧ルートから `/home` を移行し、旧 `/etc/nixos` をバックアップ領域にコピーします。コピー元は削除しません。Makeが使えない場合は `./scripts/nixos_setup.py` を直接実行できます。ephemeral rootは新規インストール向けで、実ディスクからの起動・リセットは未検証です。

## 0. 実機テストの安全性

- リポジトリの既定値は `ephemeralRoot = false` で、通常ルートは永続します。起動時リセットを有効にする構成は別途Btrfsサブボリュームを必要とし、条件が揃わない構成は評価時に拒否されます。既存インストールで有効化しないでください。
- 起動時リセットはNix評価とinitrdのビルドまで確認済みですが、実ディスクからの起動・リセットはまだ実機テストしていません。初回の実験はVMまたは消去してよい別ディスクで行い、通常使用中のOSや唯一のWindows環境では試さないでください。手順は [BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) を参照してください。
- 既存インストールで確認する場合、まず `dry-build` を実行します。これはディスクや稼働中のシステムを変更しません。`test` は設定を実行中のシステムへ一時的に反映するため、デスクトップ・ネットワーク・サービスが一時的に切り替わる可能性があります。実行する場合だけ `sudo` を付けてください。

  ```sh
  HOST=nixos
  nixos-rebuild dry-build --flake ".#${HOST}" --option accept-flake-config true
  sudo nixos-rebuild test --flake ".#${HOST}" --option accept-flake-config true
  ```

  `HOST` は `./scripts/nixos_setup.py` で選んだhostnameに置き換えます。`dry-build` の出力に `linux-...` が「will be built」として含まれる場合は、実機への適用に進まずキャッシュ設定や取得状況を確認してください。flakeのキャッシュ設定をコマンドごとに許可するため、`--option accept-flake-config true` を付けています。通常ユーザーで実行する `dry-build` に `sudo` は不要です。

## 1. インストール前に決めておく情報

| 情報 | どこで確認・決定するか |
|---|---|
| ホスト名、ログイン名 | 自分で決める。`./scripts/nixos_setup.py` で入力 |
| UX3405CA / genericプロファイル | ASUS UX3405CAだけをDMIのメーカー名と製品名で判定。それ以外はgeneric |
| インストール先ディスク、パーティション | UEFI/Windowsを確認してから決定。パーティション作成・削除・フォーマットは手動 |
| LinuxのESP（EFI System Partition） | ESPのデバイスとUUID。通常は `/boot` にマウント |
| WindowsのEFIハンドル | Windowsが別ESPにある場合、対象PCのUEFI Shellで確認。`HD0b` は現在のPCで確認済みの値であり、他PCには流用しない |
| Windows NTFS UUIDとマウント先 | Windows領域をLinuxからマウントする場合だけ必要。例 `/mnt/windows` |
| SSH公開鍵 | リモートログインに使う場合。秘密鍵ではなく `.pub` ファイル |
| rclone remote名とホーム内パス | remote認証はインストール後に `make rclone-setup` で実施 |
| Btrfsルートリセット | 新規インストールでのみ選択。通常は `false` のままでよい |

インストーラーを起動する前に、必要なデータとWindowsのBitLocker回復キーを別の場所へバックアップしてください。既存のWindowsとデュアルブートする場合は、Windowsの回復キーと起動確認を済ませるまでEFI・VMD・パーティション設定を変更しないでください。

Windows領域をNixOSから読み書きするなら、Windowsの高速スタートアップを無効にして完全シャットダウンし、NTFSが休止・dirty状態でないことを確認します。BitLockerで暗号化されたWindows領域は、通常のNTFSマウント設定だけでは読めません。

### WindowsのBitLockerをオフにする

Windows領域をNixOSから通常のNTFSとして読み書きする場合は、インストール前にBitLockerを**一時停止ではなく無効化（復号）**します。復号中もWindowsを使えますが、完了するまでは電源を切らず、AC電源に接続してください。

1. BitLocker回復キーをMicrosoftアカウント以外の安全な場所にも保存し、キーでWindowsを回復できることを確認します。
2. Windowsで「BitLockerの管理」（コントロール パネル → システムとセキュリティ → BitLocker ドライブ暗号化）を開き、OSドライブおよび必要なデータドライブごとに **BitLockerを無効にする** を選びます。Windows Homeなどで「デバイスの暗号化」が表示される場合は、設定 → プライバシーとセキュリティ → デバイスの暗号化からオフにします。
3. 復号が完了したことを確認します。「BitLockerの管理」で保護が無効になったことを確認するか、管理者ターミナルで `manage-bde -status C:` を実行し、変換状態が「完全に暗号化解除」、暗号化率が `0.0%` であることを確認します。別のWindowsボリュームも使う場合はそれぞれ確認します。
4. 高速スタートアップを無効にしてWindowsを完全シャットダウンします。

「保護の中断」は暗号化を解除せず、再起動後に保護が戻ることがあります。BitLockerを維持する場合はNTFS領域を通常のLinux NTFSマウントとして読めないため、Windows領域のマウント設定を追加しないでください。Windows自体を残す場合、BitLockerを無効にするかどうかはセキュリティ上の判断です。無効化するなら、回復キーの保管に加え、インストール後にWindowsが起動できることを確認してください。

## 2. BIOS / UEFI

BIOS画面の名前や項目は機種・ファームウェア版で異なります。以下は確認項目であり、すべてを無条件に変更する指示ではありません。

### NixOS起動に必要な項目

- **Boot mode: UEFI**。この構成はsystemd-bootを使うため、CSM / Legacy bootは無効にします。
- **USB bootを許可**し、インストーラーUSBのUEFIエントリーから起動します。
- **Secure BootはインストールUSBから起動するときは無効**にします。インストール後は、この構成のLanzaboote設定とsbctlで有効化できます。既存のUEFIキーは消去・初期化しないでください。
- インストール中はFast Bootを無効にするとUSBやUEFI Shellを選びやすくなります。必要ならセットアップ後に戻せます。
- Intel VT-x / VT-d（仮想化機能）はVMDとは別物です。VMやIOMMUを使うなら有効のままにします。通常、NixOSインストールのために無効化する必要はありません。

### Secure Bootの有効化

この構成はLanzabooteでNixOSのブートファイルに署名し、鍵は `/var/lib/sbctl` に保存します。UEFIへの登録は手動で行い、鍵や署名鍵をリポジトリへ追加しないでください。

1. WindowsのBitLocker回復キーを確保し、Windowsが現在のUEFI設定で起動することを確認します。Secure Bootの変更でBitLocker回復が必要になる場合があります。
2. NixOSで `sudo sbctl create-keys` を実行してから、`sudo nixos-rebuild switch --flake .#nixos` を実行します。
3. `sudo sbctl verify` で署名を確認します。
4. 機種に合った手順でUEFIをSetup Modeにし、NixOSへ戻って `sudo sbctl enroll-keys --microsoft` を実行します。Windows起動用のMicrosoft証明書を残すため、`--microsoft` を指定します。
5. UEFIでSecure Bootを有効にして再起動し、`bootctl status` と `sbctl status` で状態を確認します。

UEFIの項目名やSetup Modeへの移行方法は機種・ファームウェア版で異なります。**「Clear All Secure Boot Keys」など、dbxも消去する項目は選ばないでください。**詳細は [LanzabooteのSecure Boot手順](https://github.com/nix-community/lanzaboote/blob/master/docs/getting-started/enable-secure-boot.md)を確認してください。

### Windows/Linux間のBluetoothペアリングキー同期

`windowsDualBoot = true` の場合、起動時にWindows領域がマウントされていれば、Bluetoothサービスの開始前に `bt-dualboot-sync` がWindowsのSYSTEMレジストリを読み、Linux側のBlueZ設定と照合します。`false` の場合、この同期サービス自体を構成に追加しません。Windows領域がマウントできない場合は同期をスキップします。Windows領域には書き込まず、Linux側の設定を更新する前にバックアップします。初回起動では既存のWindowsキーを反映し、以後はWindows側で変更されたキーだけを同期します。

各機器は先にLinuxでペアリングし、その後Windowsでもペアリングしてください。Linux側にBlueZ設定がある機器だけが同期対象です。Classic Bluetooth機器はWindows側で最後にペアリングしないと、機器が古いキーを拒否する場合があります。

### Intel VMDについて

**Intel VMD（Volume Management Device）** はストレージ関連の機能です。ただし、UX3405CAの公開マニュアルから、全ファームウェア版で同一のVMDメニューがあることや正確なメニュー位置までは確認できません。BIOSに `VMD` / `Intel RST` / `RAID` の項目があれば、現在の値を記録してください。

- インストーラーからNVMe SSDが見えているなら、VMDを変更する必要はありません。LinuxカーネルにはVMDドライバーがあります。VMDは「Linuxでは使えない機能」ではありません。
- SSDが見えない場合は、まずUEFIのストレージ設定とLinux側の検出結果を確認します。VMDを無効化するか、ドライバーを使うかは実機とWindowsの構成を見て決めてください。
- **既存WindowsがVMD/RST経由で起動している状態で、準備なしにVMD/RSTを切り替えないでください。** Windowsが起動しなくなったりBitLocker回復キーを要求したりする可能性があります。Windowsを残すなら回復キーを確保し、現在の設定でWindowsが起動することを確認してから作業します。
- 既存の生成済みhardware configに `vmd` が明示されていなくても、別PCで同じとは限りません。そのPCで生成したhardware configと、インストーラーからのNVMe検出を確認してください。

## 3. 公式インストーラーUSBとハードウェア確認

公式NixOS ISOをUSBへ書き込み、UEFIモードで起動します。インストーラーからネットワーク接続できることを確認してください。このflakeはx86_64向けで、flake取得・大きなパッケージのダウンロードにもネットワークが必要です。

### Graphical ISOとMinimal ISO

この手順では、コンソールから操作する **Minimal ISO（64-bit Intel/AMD）を推奨**します（[公式ダウンロード](https://nixos.org/download/)）。Graphical ISOを使っても構いませんが、起動メニューで選ぶデスクトップ環境はインストーラーUSB上の一時的なライブ環境だけに適用され、インストール後のデスクトップ環境は決まりません。Graphical ISOを選んだからといって、そのデスクトップがインストールされるわけではありません。

インストール後のセッションはこのリポジトリの設定で用意します。ライブ環境のデスクトップをインストール先へ追加しないでください。このflakeにはNiri、Hyprland、Wayfire、Mango、COSMICのセッションが設定済みです。利用可能な機能は、この文書末尾の「この構成でできること」を参照してください。

ISOに `make`、`git`、Python、またはパーティション/Btrfsツールがない場合は、必要なものを一時的なシェルで用意できます。

```sh
sudo nix-shell -p git gnumake python3 parted gptfdisk btrfs-progs dosfstools rsync util-linux
```

このシェル内でセットアップとディスク操作を行います。GUIパーティションツールがあることは前提にせず、`parted` や `gdisk` などを使うか、使い慣れた別の環境で事前にパーティションを作成してください。

flakeコマンドがexperimental featureの無効を報告した場合は、このシェル内で有効にします。

```sh
export NIX_CONFIG="experimental-features = nix-command flakes"
```

前述の `sudo nix-shell ...` で開いたシェルはroot権限です。以降、このインストール手順のコマンド例はそのrootシェル内で実行する前提なので、各コマンドに `sudo` を重ねて付ける必要はありません。rootシェルを使わず通常ユーザーのまま作業する場合は、ディスク・マウント・インストールなどroot権限が必要なコマンドに `sudo` を付けてください。

まず対象を**読み取り専用で確認**します。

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

Windows Boot Managerが別ESPにある場合は、`./scripts/nixos_setup.py` でWindows NTFS領域のマウント設定とは独立して、そのPCで確認したEFIハンドルを指定します。同じESPまたはWindowsを使わない場合は空欄にします。

## 4. パーティション計画

このリポジトリのセットアップスクリプトはパーティションを作りません。`parted`、`gdisk` など理解しているパーティション管理ツールで手動作成します。既存のBtrfsとESPがあれば、`./scripts/nixos_setup.py` / `./scripts/btrfs_setup.py` でサブボリュームの作成・マウントを自動化できます。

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

ephemeral rootでは、既存BtrfsパーティションとESPを用意したあと、
`make setup` の自動セットアップでサブボリューム作成とマウントを
行えます。自動化する場合は、以下の手動サブボリューム作成コマンドを実行
せず、[BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) の手順に進んでください。
このコマンドはパーティション作成・フォーマットは行いません。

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

### B. 起動時ルートリセット

`ephemeralRoot = true` の詳細な専用手順、必要なBtrfsサブボリューム、永続化パス、インストール後の確認方法は [BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) を参照してください。実機での起動・リセットは未検証です。

## 6. セットアップスクリプトを実行する

通常ルートではリポジトリを `/mnt/etc/nixos` に置きます。ephemeral rootの自動作成ではインストーラー側の一時領域（例 `/root/my-nixos`）からセットアップを実行してください。スクリプトは設定リポジトリを `/mnt/target/persist/etc/nixos` にコピーします。Makeが使えない場合は `./scripts/nixos_setup.py` を直接実行できます。詳細は [BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) を参照してください。ここで示す `git clone`、`make setup` はrootシェル内で実行します。通常ユーザーのシェルから実行する場合は、root所有の保存先を作る操作とセットアップスクリプトの実行権限・書き込み先を別途整えてください。

```sh
# 通常ルートで、ファイルシステムを手動でマウント済みの場合
mkdir -p /mnt/etc/nixos
git clone https://github.com/roe680/my-nixos.git /mnt/etc/nixos
cd /mnt/etc/nixos
make setup
```

```sh
# ephemeral rootで自動サブボリューム作成する場合
git clone https://github.com/roe680/my-nixos.git /root/my-nixos
cd /root/my-nixos
make setup
```

`make setup` では以下を入力します。

1. hostname、username
2. hardware profile（ASUSかgeneric）
3. ルートリセットを使うか（使う場合は新規インストールのみ）
4. Secure BootをLanzabooteで有効にするか（`secureBoot = true/false`。鍵作成・登録とUEFI側の有効化は別途手動）
5. SSH公開鍵（任意）
6. Windowsとのデュアルブート機能を有効にするか（`windowsDualBoot = true/false`）
7. 有効にした場合のみ、Windows NTFS UUID・マウント先（任意）と、別ESP用UEFI Shell handle（任意）
8. rclone remote名とホーム内マウント先（任意。認証はインストール後）
9. ephemeral rootを選んだ場合、サブボリュームを自動作成するか（BtrfsパーティションとESPを指定。パーティションの作成・フォーマットはしない）
10. hardware configを生成するか。自動作成時は `/mnt/target` が既定値

setupは、指定したrootが正確なマウントポイントか確認し、次の2つを生成します。

- `nixos-generate-config --root <target> --dir <temporary-dir>`：マウント済みの対象rootからファイルシステム、swap、initrd向けデバイス情報を検出し、`hardware/hardware-configuration.nix` に保存します。
- `nix run nixpkgs#nixos-facter -- -o facter.json`：実行中のインストーラー環境でFacterをroot実行し、CPU、GPU、コントローラー、周辺機器、SMBIOSなどのレポートを `hardware/facter.json` に保存します。

Facterはファイルシステムのマウント定義を生成しないため、`nixos-generate-config` も引き続き使用します。両方のファイルは検証後に置き換えられ、既存ファイルはタイムスタンプ付きでバックアップされます。**検出結果はマウント済みの状態に依存する**ため、`/boot`、`/home`、`/nix` などを先に正しい場所へマウントしてください。

`hardware/hardware.nix` は `facter.json` が存在するときに `hardware.facter.reportPath` で読み込みます。Facterの標準設定は自動検出に任せ、手動で設定したASUS用kernel params、Intel NPU、GPU追加パッケージなどは同ファイルに残します。`./scripts/nixos_setup.py` は `hardware/hardware.nix` を上書きしません。

FacterレポートにはSMBIOSなどのハードウェア識別情報が含まれる場合があります。公開リポジトリへ追加する前に `hardware/facter.json` を確認し、シリアル番号などの個人識別につながる値があれば除去してください。Git flakeは未追跡ファイルを入力に含めないため、確認後にレポートを使う場合は `git add hardware/facter.json` でそのファイルだけをGit indexへ追加してから評価します。

### hardware profileの注意

`./scripts/nixos_setup.py` はDMIのメーカー名と製品名がそれぞれASUS、UX3405CAに一致するときだけ `ux3405ca` を候補にします。それ以外は `generic` が候補です。`ux3405ca` profileには `i915.force_probe` / `xe.force_probe`、NPU、タッチパッド名など機種固有の設定があります。異なる機種では選ばないでください。genericでも共通の開発環境やMPLAB Xなどは設定されます。

### hardware configを単独で出力したい場合

`nixos-generate-config --show-hardware-config` はファイルを作らず標準出力に表示します。`--dir` は通常の設定ファイル出力先を変えるオプションです。`--no-filesystems` はBtrfsだけでなく**すべての**ファイルシステム・swap設定を省略します。デバイス検出に権限が必要な場合、`--dir` を指定しても回避できません。権限エラーが出たらインストーラー上のrootシェルで実行するか、setupスクリプトをroot権限で実行してください。

## 7. 既存環境の設定変更とflake管理

インストール後、リポジトリ内で `make config` を実行すると、対話型のConfiguration Managerを起動できます。Python標準ライブラリだけで動作し、追加のPythonパッケージは不要です。

主な操作:

- **Machine settings**: hostname、username、hardware profile、ephemeral root、Secure Boot（`secureBoot`）、Windows dual-boot（`windowsDualBoot`）を変更します。保存前の設定はタイムスタンプ付きバックアップとして残します。
- **Add flake input**: 入力名とURLを指定して `flake.nix` に単純な `.url` 定義を追加し、`nix flake lock` でlockを生成します。失敗した場合は `flake.nix` と `flake.lock` をバックアップから復元します。
- **Update flake inputs**: `flake.lock` に登録済みの入力から更新対象を複数選択し、`nix flake lock --update-input <name>` を実行します。失敗時は `flake.lock` をバックアップから復元します。更新後は `git diff -- flake.nix flake.lock` で差分を確認してください。
- **Validate configuration**: Python unittest、`nix flake check --no-build`、対象ホストの `nixos-rebuild dry-build` を順に実行します。
- **Apply configuration**: dry-build成功後に確認を求め、承認された場合だけ `sudo nixos-rebuild switch` を実行します。
- **Audit INSTALLATION.md**: 重要な設定項目やコマンドがインストールガイドに記載されているかを簡易チェックします。

このマネージャーは単純な `.url` 形式の入力追加と、既存入力の更新を支援します。`inputs.foo = { ... };` のような複雑な入力定義の編集・削除は自動化しません。削除や `follows` などの高度な設定は `flake.nix` を明示的に編集してから `nix flake lock` と検証を行ってください。Secure Bootの鍵作成・登録、UEFI設定変更、ディスク操作は自動実行しません。

Configuration Managerはインストール済み環境向けの管理機能です。新規インストールでは従来どおり `make setup` を使います。

## 8. 評価してインストールする

生成されたhardware config、hostname、subvolume、ESPを確認します。通常ルートの場合:

```sh
HOST=nixos
USERNAME=roe
nixos-rebuild dry-build --flake "/mnt/etc/nixos#${HOST}" --option accept-flake-config true
nixos-install --root /mnt --flake "/mnt/etc/nixos#${HOST}" --no-root-passwd --option accept-flake-config true
nixos-enter --root /mnt -c "passwd ${USERNAME}"
```

`dry-build` の出力に `linux-...` が「will be built」として含まれる場合は、インストールを始めずキャッシュ設定や取得状況を確認してください。dry-buildは実ビルドを行わず、実際のビルドは `nixos-install` に任せます。flakeのnixConfigは信頼確認が必要なため、初回を含むコマンドに `--option accept-flake-config true` を付けています。ephemeral rootのコマンドは [BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) を参照してください。

インストール後のswitchでも同じflake設定を許可します:

```sh
sudo nixos-rebuild switch --flake "/etc/nixos#<hostname>" --no-reexec --option accept-flake-config true
```

Git flakeは未追跡ファイルを入力に含めません。Facterレポートを使う場合は内容を確認して `git add hardware/facter.json` でそのファイルだけを追加してから評価してください。バックアップや秘密ファイルを含めて `git add .` / `git add -N .` しないでください。

`HOST` と `USERNAME` は `./scripts/nixos_setup.py` で選んだ値に変更し、実行前にコマンドを読み直してください。自動サブボリューム作成時は設定が永続領域にあるため、flakeパスを `/mnt/target/persist/etc/nixos` にします。インストール完了後:

```sh
sync
umount -R /mnt
reboot
```

`/mnt/target` を使うephemeral rootの場合のインストール・アンマウント手順は [BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) を参照してください。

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

インストーラー中にroot所有でcloneした場合、初回起動後にリポジトリをユーザーから編集できるよう所有者を変更します。

```sh
sudo chown -R "$(id -un):$(id -gn)" /etc/nixos
```

ephemeral rootのマウント確認とリセット試験は [BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) の手順に従ってください。

この構成で `@snapshots` は保存先を用意するだけで、snapper等の定期スナップショットや自動ロールバックは設定していません。root reset自体もバックアップの代わりにはなりません。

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
- [Microsoft BitLocker operations guide](https://learn.microsoft.com/en-us/windows/security/operating-system-security/data-protection/bitlocker/operations-guide) — BitLockerを無効化して復号する手順

## この構成でできること

この節は、インストール後にこのリポジトリの設定が提供する機能の概要です。機種固有の機能、Windows側の準備が必要な機能、初期設定やアカウント認証が必要な機能は、それぞれの条件も記載しています。

### デスクトップと日常操作

- Waylandセッションとして **Niri、Hyprland、Wayfire、Mango、COSMIC** を用意しています。Niriを中心に、各コンポジター用のキーバインドや起動設定も管理します。
- **Noctalia Shell** のランチャー、コントロールセンター、壁紙・セッション操作、通知、下部バーのウィジェットを利用できます。ランチャーは画面中央に表示します。スクリーンショット、音量、輝度、メディア操作などもキーバインドから実行できます。
- **日本語ロケール、東京のタイムゾーン、jp106配列、fcitx5/Hazkey** を設定しています。日本語フォントとCJKフォントも含みます。
- **Zellij Terminal** を標準のデスクトップ端末として使い、Niriなど各コンポジターの端末起動キーと `TERMINAL` 環境変数から起動します。ZellijのフォントはUDEV Gothic 35NFLG Medium・10.5pt、背景は `#000109`、カーソルは点滅するバーに設定しています。Alacrittyも別の端末として残しています。Yazi、btop、lazygit、fzf、ripgrepなどのファイル操作・検索・監視ツールも用意しています。
- ブラウザー、画像・動画ビューア、GIMP、LibreOffice、Thunderbird、Discord、Obsidian、Blender、VS Code、Zedなどのデスクトップアプリを含みます。Zen Browserを既定ブラウザーに設定しています。

### 開発、仮想化、ゲーム

- Nix flakes、C/C++向けビルドツール、pkg-config、Nix-ldと主要なグラフィックス・音声ライブラリーを設定しています。リポジトリにはRust、C/C++、Zig、Swiftなどの開発用テンプレートもあります。
- MPLAB X、XC8、Arduino/USBシリアル機器向けのudevルール、probe-rs用ルールを含みます。ASUS UX3405CA以外では、機種固有設定を使わないgenericプロファイルを選んでください。
- rootless Podman（Docker CLI互換）と、QEMU/KVM・libvirt・virt-managerによる仮想マシンを利用できます。仮想マシンのSecure Boot検証向けにswtpmも設定しています。
- Steam、Gamescope、Proton/Wine系ツールを利用できます。Steam Remote Play、専用サーバー、ローカルネットワーク転送向けのファイアウォール設定も含みます。
- Ollamaとゲーム・開発用ツールを設定していますが、Ollamaのモデルや各サービスのアカウントは自動で用意されません。必要なものをインストール・ログインしてください。

### 音声、映像、ハードウェア

- PipeWireでALSA/PulseAudio互換の音声を提供し、EasyEffectsで音声処理を行えます。OBS StudioはWayland画面キャプチャ、PipeWire音声キャプチャ、仮想カメラに対応します。
- ASUS UX3405CAプロファイルではIntelグラフィックス、NPU、メディア処理、電源管理、機種固有のカーネル設定を有効にします。電源プロファイルとCPUスケジューラーも設定しています。
- USBマウスレシーバー接続時のタッチパッド制御、キーボードバックライト、輝度やメディアキーの操作を用意しています。これらの一部は対象ASUS機種専用です。
- ASUSのWindowsドライバー領域がマウントされていれば、`make speaker-tuning-setup` でスピーカー調整データをEasyEffects用に変換できます。元のWindowsドライバーは同梱せず、生成データもリポジトリには保存しません。

### Windows連携、ストレージ、起動

- `hosts/nixos/machine-settings.nix` の `windowsDualBoot = true` でWindows連携を有効化します。`false` の場合、Windowsの起動メニュー項目、NTFS自動マウント、Bluetoothキー同期、Windowsスピーカーチューニング用ヘルパーを無効にします。
- 有効時はUEFI上でNixOSとWindowsを起動でき、Windowsが別のEFI System Partitionにある場合は対象PCで確認したUEFI Shellのハンドルを指定します。NTFS UUIDとマウント先は任意です。
- WindowsのNTFS領域がマウントできる場合、WindowsのBluetoothキーをLinuxのBlueZへ同期します。Linux側のペアリング情報は更新前にバックアップします。
- DMMGamePlayerのURIハンドラーと、Windows上のASUSスピーカー調整データを扱うヘルパーがあります。DMMGamePlayer自体はインストールせず、Steamで起動済みのプロセスへURIを渡します。
- 現在のホスト設定はBtrfsの永続ルートです。新規インストール向けの任意機能として、起動時にrootサブボリュームを初期状態へ戻すephemeral rootもありますが、既定では無効です。自動スナップショットやロールバックは設定していません。
- LanzabooteとsbctlによるSecure Boot署名の構成を含みますが、鍵の作成・UEFIへの登録・ファームウェア側のSecure Boot有効化は手動です。WindowsとのデュアルブートではMicrosoft証明書を含む鍵登録が必要です。

### ネットワーク、認証、運用上の注意

- NetworkManager、SSH、polkit、GNOME Keyring、1Password、rcloneなどを設定しています。SSHのパスワード認証は無効です。rcloneの認証情報、GitHub/Steam/1Passwordのログインはインストール後に個別に設定します。
- Nixストアの最適化と週次ガベージコレクションを設定しています。Windows共有やクラウドドライブのマウント、EasyEffectsの起動など、セッション開始時に実行する処理もあります。
- `make setup` はパーティションの作成・フォーマットを行いません。Windows EFIハンドル、UUID、BitLocker、Secure Boot、ephemeral rootなどは実機ごとに確認してください。特にephemeral rootは実ディスク上の起動・リセットが未検証で、バックアップの代わりにはなりません。


## 10. 検証できることと実機で確認すること

検証は「既存のNixOS上で安全に確認できる範囲」と「インストーラーUSBから実際にインストールしないと確認できない範囲」を分けます。前者の成功は、後者の成功を保証しません。

### 既存のNixOS上で確認できること

| 確認項目 | 方法 | 権限・影響 |
|---|---|---|
| Pythonスクリプトの単体テスト | `python3 -m unittest discover -s scripts` | 通常ユーザー。テストが存在する場合に実行 |
| flakeの評価・静的チェック | `nix flake check --no-build` | 通常ユーザー。実ビルドやディスク操作はしない |
| 対象ホストのビルド可能性 | `nixos-rebuild dry-build --flake .#<hostname> --option accept-flake-config true` | 通常ユーザー。システムには適用しない |
| 実行中システムへの一時適用 | `sudo nixos-rebuild test --flake .#<hostname> --option accept-flake-config true` | sudo必須。稼働中のサービスやデスクトップが切り替わる可能性あり |
| 設定マネージャー | `make config` から設定表示・編集・検証を確認 | 通常ユーザー。保存先がユーザー所有であること |
| 現在のBtrfs構成の調査 | `sudo btrfs filesystem show`、`sudo btrfs subvolume list /`、`findmnt -t btrfs` | 調査のみ。サブボリューム作成・削除はしない |
| 生成済み設定の構文確認 | `nix-instantiate --parse hardware/hardware-configuration.nix`、`nix-instantiate --parse hosts/nixos/machine-settings.nix` | 通常ユーザー。構文確認のみ |

現在使用中の唯一のOSで、ephemeral rootを有効にして `switch` / `test` しないでください。既存のBtrfsを使ったセットアップスクリプトの動作確認も、実データのあるサブボリュームでは行わず、VMまたは使い捨てのBtrfsイメージ・ディスクで実施してください。

### 実機インストールで初めて確認できること

- インストーラーUSBがUEFIモードで起動し、対象NVMe・コントローラー・ネットワークを正しく認識すること。
- 実際のマウント構成から生成した `hardware-configuration.nix` とFacterレポートで、root・ESP・swap・`/home`・`/nix` のUUIDやマウント先が正しいこと。
- `nixos-install` が完了し、systemd-bootからインストール済みNixOSが起動すること。
- 初回起動後にユーザー、sudo、ネットワーク、デスクトップ、音声、GPU、周辺機器、各systemdサービスが正常に動くこと。
- Windowsを残す場合、Windows Boot ManagerとNixOSの両方が起動し、NTFSマウント・Bluetoothキー同期など有効化した連携機能が動くこと。BitLocker回復キーも手元にあること。
- Secure Bootを使う場合、鍵の作成・署名・Microsoft証明書を含む登録・UEFI設定変更後に、NixOSとWindowsの両方が起動すること。
- ephemeral rootを使う場合、再起動後にrootだけが初期状態へ戻り、`/home`・`/nix`・`/persist` など必要な永続データが残ること。リセット後も起動できること。

### 実機試験の順番

1. まずVMまたは消去してよい別ディスクで通常ルートのインストールと初回起動を確認します。
2. 次にWindowsを残す実機で、既存Windows領域とESPを変更しない計画を確認してからデュアルブートを試します。
3. Secure Bootは通常起動とWindows起動を確認した後、回復キーを確保した状態で別工程として試します。
4. ephemeral rootは最後に、使い捨て環境で永続化対象とリセット動作を確認します。唯一のOSや普段使いの環境で最初の試験をしないでください。

現時点で、ephemeral rootの実ディスク起動・リセット、Windowsデュアルブートの別ESP経由、Secure Bootの鍵登録を含む一連の実機試験は完了したものとして扱いません。確認できた項目だけをテスト記録に残してください。
