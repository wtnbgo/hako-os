# 1b. Rockchip 機の準備 (U-Boot)

[English](../en/1b-rockchip-setup.md) / [1 章に戻る](1-実機の準備.md)

Rockchip の SoC の機種で、SD の hako を起動する手順です。Qualcomm 機と違って OpenABL も EDL も使いません。
ブートローダー (mainline の U-Boot) は**イメージの中に入っている**ので、SD に書いて挿せば起動します。
内蔵 eMMC に純正の Android が残っているときだけ、eMMC のローダーの前半を書き換える作業が加わります。

今の対象は次の機種です。

| 機種 | SoC | U-Boot のパッケージ | イメージ |
|---|---|---|---|
| Anbernic RG353M | RK3566 | `u-boot-rgxx3` (mainline U-Boot v2026.01) | `rg353m-dev.img` |

## 起動のしくみ

Rockchip の SoC は、本体の ROM が**内蔵 eMMC → SD の順に**、セクター 64 にあるローダーを探して読みます。

| 位置 | 中身 | 役目 |
|---|---|---|
| セクター 64 | idbloader: TPL (Rockchip の DDR 初期化、rkbin) + SPL (U-Boot の前半) | DDR を初期化し、U-Boot の本体を読む |
| セクター 16384 | U-Boot の本体 (FIT: U-Boot + TF-A の bl31) | ESP の `extlinux/extlinux.conf` を読んでカーネルを起動する |
| 16MiB 以降 | パーティション (ESP、rootA など) | hako |

`rg353m-dev.img` には、この配置で `u-boot-rgxx3` の `u-boot-rockchip.bin` が書かれています (`elbe/rg353m-dev.xml` の `<binary>`)。

```mermaid
flowchart TD
    ROM["本体の ROM"] -->|"1. eMMC のセクター 64"| E["eMMC のローダー"]
    ROM -->|"2. eMMC に無ければ SD のセクター 64"| S["SD の idbloader (TPL + SPL)"]
    S --> SU["SD セクター 16384: mainline の U-Boot"]
    SU -->|"extlinux"| HAKO["hako"]
    E -->|"純正の Android のローダー"| AND["Android (SD は見ない)"]
    E -->|"mainline の SPL (ROCKNIX や下の「併用」)"| SU
```

ROM は eMMC を先に読むので、**SD から起動できるかどうかは eMMC のローダー次第**です。

| 内蔵 eMMC | 結果 |
|---|---|
| mainline 系のローダー (ROCKNIX を eMMC に入れたもの、下の「Android と併用する」で書いたもの) | 起動する。eMMC の SPL が SD を先に探し、SD の U-Boot 本体を読み込む |
| 空 (ローダーが無い) | ROM が SD のローダーを直接読むので起動するはず (未確認) |
| 純正の Android (Rockchip の miniloader) | **起動しない**。SD を挿していても Android が起動する (実機で確認)。下の「Android と併用する」へ |

## 用意するもの

- 対応機種の本体と microSD カード (8GB 以上)
- USB-C ケーブル (本体の **DC と書かれた端子**で PC につなぐ。USB ガジェットはこちら側)
- eMMC に純正の Android がある場合: Linux の PC と `rkdeveloptool` (Ubuntu / Debian のパッケージ)
- 通常の手順では、シリアルコンソールは要りません (下の「確かめ方」の参考を参照)。

## 1. SD から起動する

1. `rg353m-dev.img` を作って microSD に書く ([1 章](1-実機の準備.md) の「イメージを用意して SD に書く」。`SOC=RK3566`、`BOARD=rg353m`)。
2. 電源を切り、OS 用のスロット (TF1 / INT) に挿して、何も押さずに電源を入れる。
3. DC の端子で PC につなぎ、`ssh -o HostKeyAlias=rg353m root@192.168.7.2`。

Android が起動したら、eMMC に純正のローダーがあります。次の「Android と併用する」を行ってください。

## 2. Android と併用する (純正の Android が eMMC にある場合)

純正のローダーは SD を見ないので、eMMC の**ローダーの前半だけ**を mainline のもの (`u-boot-rgxx3` の idbloader) に差し替えます。
Android のパーティションと Android 用の U-Boot (eMMC のセクター 16384) はそのまま残るので、次のように起動を選べます。

| 起動のしかた | 起動するもの |
|---|---|
| hako の SD を挿して、何も押さずに電源 | hako |
| **音量 + を押しながら**電源 (2〜3 秒で離す) | Android |
| SD を挿さずに電源 | Android |

```mermaid
flowchart TD
    ROM["本体の ROM"] --> SPL["eMMC セクター 64: mainline の TPL + SPL<br>(u-boot-rgxx3 の idbloader)"]
    SPL -->|"SD あり・音量 + なし"| SDU["SD セクター 16384: mainline の U-Boot"]
    SPL -->|"音量 + を押している / SD なし"| EMU["eMMC セクター 16384: Android 用の U-Boot<br>(Rockchip 版 2017.09)"]
    SDU -->|"extlinux"| HAKO["hako"]
    EMU --> AND["Android"]
```

- 音量 + を押していると、SPL は SD を飛ばし、Android 用の U-Boot に 2 つのことを伝えてから渡します (`u-boot-rgxx3` のパッチ `0011`)。
  1 つは「eMMC から起動した」という印 (ATAG_BOOTDEV) です。これが無いと、その U-Boot は自分で SD を探して hako を起動してしまいます。
  もう 1 つは起動モード「通常」です。これが無いと、充電器がつながっているときに充電画面に入って画面を消します (電源の長押しで先に進む)。
- 音量 - ではないのは、Android 用の U-Boot が、音量 - (その U-Boot の呼び名では KEY_VOLUMEUP) か F を押したままだとダウンロードモードに入るためです。

書き込みは、純正のローダーの Loader モードで行います (PC は Linux)。

1. `u-boot-rgxx3` の .deb から idbloader を取り出す:

   ```sh
   dpkg-deb -x u-boot-rgxx3_*_arm64.deb uboot
   dd if=uboot/usr/lib/u-boot/rgxx3/u-boot-rockchip.bin of=idbloader.img bs=512 count=8128
   ```

   eMMC のセクター 64〜8191 (Android の最初のパーティションの手前まで) に書く分です。TPL + SPL の後ろは 0xff で埋まっているので、
   古いローダー (予備のコピーがある) も消えます。
2. 本体の電源を切り、**F と音量 - を押しながら**電源を入れて、DC の端子で PC につなぐ。`rkdeveloptool list` に `Loader` と出る。
3. 元のローダーを控えてから、idbloader を書く (人が了承してから):

   ```sh
   rkdeveloptool read 0 $((8192 * 512)) loader-area-before.bin   # 長さはバイト数 (Pine64 版の 1.32)
   rkdeveloptool write 64 idbloader.img
   rkdeveloptool reset
   ```

- 一度書けば、あとの更新は hako の上から `dd if=idbloader.img of=/dev/mmcblk0 bs=512 seek=64 conv=fsync` でできる。
- `rkdeveloptool` で `Creating Comm Object failed` と出るときは、USB の権限が足りない。Ubuntu のパッケージは機器を `rkdeveloptool` グループにするので、
  自分をそのグループに入れる。

## 元に戻す

- 一時的に Android: 起動時に音量 +、または SD を抜いて起動。
- 純正のローダーに戻す: 控えた `loader-area-before.bin` のセクター 64〜8191 を書き戻す
  (hako の上から `dd if=loader-area-before.bin of=/dev/mmcblk0 bs=512 skip=64 seek=64 count=8128 conv=fsync`、または Loader モードで `rkdeveloptool write`)。
  メーカーの更新ファイルにある `MiniLoaderAll.bin` を `rkdeveloptool upgrade-loader` で書いてもよい。
- eMMC のローダーが壊れて何も起動しないときは、MaskROM モードになる (eMMC にローダーが無い状態。`rkdeveloptool list` で `Maskrom`)。
  `rkdeveloptool boot MiniLoaderAll.bin` で RAM にローダーを送ってから、上と同じ手順で書ける。
- Android ごと戻す: メーカーの更新ファイル (RKFW 形式) を展開し、`parameter.txt` の配置どおりに各パーティションを `rkdeveloptool write` で書く。

| モード | 入り方 | `rkdeveloptool list` |
|---|---|---|
| Loader (純正のローダーの USB モード) | 純正のローダーがある状態で、F + 音量 - を押しながら電源 | `Loader` |
| MaskROM (ROM の USB モード) | eMMC にローダーが無いとき。mainline の SPL を書いた後は、F + 音量 - でも普通に起動する | `Maskrom` |

## RG353M で確認したこと

- 画面・タッチ・パッド (F ボタンは HOME)・音 (ヘッドホンの抜き差しで切り替え)・USB・GPU (panfrost)・Wi-Fi。
- Wi-Fi は `iwctl station wlan0 connect "<SSID>"` でつなぐ (パスフレーズは iwd が `/var/lib/iwd/` に保存し、次から自動でつながる)。
  RTL8821CS (rtw88、SDIO) で、5GHz につないで Debian のミラーから約 5MB/s。
- USB-C は 2 つある。DC ポートは USB のデバイスモード (PC とのネットワーク・シリアル)、OTG ポートは USB のホスト。
  両方を同時に使えるので、DC で ssh しながら OTG に機器をつなげる。
  - OTG ポートの給電 (RK817 の OTG スイッチ) はどこからも使われておらず、起動時に切られていた。
    カーネル 7.2.11-3 のパッチ (`0002-rg353x-power-the-otg-port.patch`) で、ホスト側の USB2 PHY の電源にした。
  - USB カメラ (UVC、Elecom UCAM-C520FBBK) が high-speed でつながり、`v4l2-ctl` で 1280x720 の MJPEG が取れた (`uvcvideo` は 7.2.11-3 から)。
  - 起動中に OTG に機器を挿すと、その瞬間に DC 側の接続が full-speed に落ちて ssh が切れることがある (DC のケーブルを挿し直すと戻る)。
    機器を挿したまま起動すれば両方 high-speed で動く。
  - USB オーディオ (`snd-usb-audio`) はカーネルに組み込み。カメラのマイクがサウンドカードとして出た。
    USB-C の DAC 内蔵イヤホンは PipeWire の出力先として現れて鳴った。
    `51-rg353m.conf` (rg353m-bsp 0.1.2) で USB と Bluetooth の音声を rk817 より優先にしたので、挿すとそちらが標準の出力になり、抜くと本体に戻る。
- 詳しくはリファレンスの `rg353m-bsp` と `u-boot-rgxx3` の項。

## 類似機種への対応

カーネル・bsp・イメージ定義の作り方は [4 章](4-新しい機種への対応.md) の共通の手順です。ここでは起動まわり (U-Boot) について、
機種がどれだけ近いかで分けて書きます。

### RGxx3 系 (U-Boot はそのまま使える)

`u-boot-rgxx3` の U-Boot (`anbernic-rgxx3-rk3566_defconfig`) は、ADC の値で次の機種を見分け、それぞれの DTB の名前を U-Boot の環境変数 `fdtfile` に入れます。

| 機種 | DTB |
|---|---|
| Anbernic RG353M | `rk3566-anbernic-rg353p.dtb` (RG353P と同じ) |
| Anbernic RG353P / RG353PS | `rk3566-anbernic-rg353p.dtb` / `rk3566-anbernic-rg353ps.dtb` |
| Anbernic RG353V / RG353VS | `rk3566-anbernic-rg353v.dtb` / `rk3566-anbernic-rg353vs.dtb` |
| Anbernic RG503 | `rk3566-anbernic-rg503.dtb` |
| Anbernic RG ARC-D / ARC-S | `rk3566-anbernic-rg-arc-d.dtb` / `rk3566-anbernic-rg-arc-s.dtb` |
| Powkiddy RGB30 / RK2023 / RGB10MAX3 | `rk3566-powkiddy-rgb30.dtb` / `rk3566-powkiddy-rk2023.dtb` / `rk3566-powkiddy-rgb10max3.dtb` |

これらの機種では、

- U-Boot: `u-boot-rgxx3` をそのまま使う。イメージ定義の `<binary>` の行もそのまま。
- カーネル: `SOC=RK3566` の同じカーネル (ROCKNIX の RK3566 の DTS を全部含む)。
- bsp: `rg353m-bsp` をコピーし、`/etc/default/<機種>-esp` と `<機種>-update-esp` の `DTB=` を上の表の名前にする
  (extlinux は `fdt` で DTB を名指しするので、U-Boot の `fdtfile` は使っていない)。パッドの入力機器 (`<機種>-padmerge`)、
  画面の向き、音の UCM も機種に合わせる。
- 音量 + で Android を選ぶパッチは、音量 + が GPIO3_A7 にある前提です。RGxx3 の共通の DTS (`rk3566-anbernic-rgxx3.dtsi`) と
  Powkiddy RK2023 系の DTS はそうなっています。違う機種は `rgxx3_vol_up_held()` を直します。確認済みは RG353M だけです。
- 純正の Android のローダーが SD を見るかどうか、Android 用の U-Boot が ATAG と起動モードを同じように読むかは、機種 (メーカーのファームウェア) ごとに確かめます。

### 同じ RK3566 / RK3568 の別の系統

U-Boot の defconfig が違うので、`packages/u-boot-rgxx3` をコピーして `u-boot-<系統>` を作ります。

| 直すところ | 内容 |
|---|---|
| `debian/rules` の defconfig | mainline U-Boot の `configs/` から、その機種のもの |
| `patches/` | ROCKNIX のパッチは RGxx3 用。`0011` (音量 + で Android) は board ファイルに入るので、その機種の board ファイルに合わせて作り直す |
| TPL (DDR 初期化) と TF-A | 同じ SoC なら `rk3568_ddr_*.bin` と `PLAT=rk3568` のまま |
| イメージ定義 | `<binary>` の行を新しいパッケージのファイルにする。最初のパーティションは 16MiB (セクター 32768) 以降のまま |

### 別の Rockchip の SoC (RK3326、RK3588 など)

- カーネル: `kernel/soc/<SOC>.conf` を足して作る ([4 章](4-新しい機種への対応.md))。ROCKNIX にその SoC のデバイスがあれば、パッチと DTS の元にできる。
- U-Boot: rkbin のその SoC の DDR 初期化 (`rk3326_ddr_*.bin`、`rk3588_ddr_*.bin` など) と TF-A の `PLAT=` を変える。RK3588 などは rkbin の bl31 を使う機種もある。
- セクター 64 に idbloader、16384 に U-Boot の本体、という配置は Rockchip の SoC で共通です。

### 確かめ方

1. ROCKNIX など動く配布物を SD から起動し、基準データを取る ([4 章](4-新しい機種への対応.md))。ROCKNIX の U-Boot の設定とパッチも控える。
2. 起動しないときは、まず SD を ROCKNIX など動く配布物に替えて、本体と SD のどちらの問題かを分ける。
   ブートローダーの段階で止まるときは、画面に何も出ないので、ROCKNIX の U-Boot との違い (設定とパッチ) から当たりをつける。
3. 最初は SD だけで試す (eMMC には触らない)。eMMC に純正のローダーがあって SD から起動しない機種だけ、上の「Android と併用する」を検討する。
   eMMC に書く前に、`rkdeveloptool read` で先頭 (少なくともセクター 0〜8191) を控える。

> **参考: シリアルコンソール**
> 開発に使った RG353M では、基板上にたまたまシリアル (UART2) のパターンを見つけ、そこから線を引き出して
> 3.3V の USB シリアル (1500000 baud) につなぎました。TPL・SPL・U-Boot・カーネルの出力がすべて見えるので、
> 純正のローダーが SD を見ないことや、Android 用の U-Boot が ATAG で起動先を決めることは、これで確かめています。
> ただし、本体を開けて基板に手を加える作業で、どの機種・個体でもできるとは限りません。この章の手順はシリアルなしで進められます。

## エージェントへの頼み方 (例)

- 「RG353M の SD から起動しない。ROCKNIX の SD では起動するので、ROCKNIX の U-Boot と `u-boot-rgxx3` の設定とパッチの違いを調べて」
- 「eMMC に Android があるので併用したい。idbloader を取り出して、書く前に控えるものと書くコマンドを見せて」
- 「RG353V に対応したい。rg353m-bsp との違い (DTB、パッド、画面) を ROCKNIX の DTS から調べて一覧にして」

eMMC への書き込み (`rkdeveloptool write`、eMMC への `dd`) は、人が了承してから行ってください。
