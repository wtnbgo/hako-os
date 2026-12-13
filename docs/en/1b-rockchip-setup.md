# 1b. Rockchip devices (U-Boot)

[日本語](../ja/1b-Rockchip機の準備.md) / [back to chapter 1](1-device-setup.md)

How to boot hako from the SD card on a device with a Rockchip SoC. Unlike the Qualcomm devices, there is no OpenABL and no EDL:
the boot loader (mainline U-Boot) is **inside the image**, so writing it to an SD card and inserting it is enough.
Only when stock Android is still on the internal eMMC is there one more step: replacing the first stage of the eMMC loader.

The devices covered now:

| Device | SoC | U-Boot package | Image |
|---|---|---|---|
| Anbernic RG353M | RK3566 | `u-boot-rgxx3` (mainline U-Boot v2026.01) | `rg353m-dev.img` |

## How it boots

On Rockchip SoCs the boot ROM looks for a loader at sector 64, **first on the internal eMMC, then on the SD card**.

| Where | What | Role |
|---|---|---|
| sector 64 | idbloader: TPL (Rockchip's DDR init, rkbin) + SPL (first stage of U-Boot) | sets up DDR and loads U-Boot proper |
| sector 16384 | U-Boot proper (FIT: U-Boot + TF-A bl31) | reads `extlinux/extlinux.conf` on the ESP and starts the kernel |
| from 16MiB | partitions (ESP, rootA, ...) | hako |

`rg353m-dev.img` has `u-boot-rockchip.bin` from `u-boot-rgxx3` in this layout (`<binary>` in `elbe/rg353m-dev.xml`).

```mermaid
flowchart TD
    ROM["boot ROM"] -->|"1. eMMC sector 64"| E["eMMC loader"]
    ROM -->|"2. if none on the eMMC: SD sector 64"| S["SD idbloader (TPL + SPL)"]
    S --> SU["SD sector 16384: mainline U-Boot"]
    SU -->|"extlinux"| HAKO["hako"]
    E -->|"stock Android loader"| AND["Android (ignores the SD card)"]
    E -->|"mainline SPL (ROCKNIX, or 'Next to Android' below)"| SU
```

The ROM reads the eMMC first, so **whether the SD card boots depends on the eMMC loader**.

| Internal eMMC | Result |
|---|---|
| a mainline-based loader (ROCKNIX installed to the eMMC, or the one written in "Next to Android" below) | boots: the eMMC SPL looks at the SD card first and loads U-Boot proper from it |
| empty (no loader) | should boot: the ROM reads the SD card's loader directly (not checked) |
| stock Android (Rockchip miniloader) | **does not boot**: Android starts even with the SD card inserted (checked on the device). See "Next to Android" below |

## What you need

- A supported device and a microSD card (8GB or larger)
- A USB-C cable (into the port marked **DC**; that is the USB gadget side)
- With stock Android on the eMMC: a Linux PC and `rkdeveloptool` (Ubuntu / Debian package)
- The normal procedure needs no serial console (see the note under "How to check" below).

## 1. Boot from the SD card

1. Build `rg353m-dev.img` and write it to a microSD card ("Prepare the image and write it to SD" in [chapter 1](1-device-setup.md); `SOC=RK3566`, `BOARD=rg353m`).
2. Power off, insert it into the OS slot (TF1 / INT), and power on without pressing anything.
3. Connect the DC port to the PC and run `ssh -o HostKeyAlias=rg353m root@192.168.7.2`.

If Android starts, the stock loader is on the eMMC. Go on with "Next to Android".

## 2. Next to Android (stock Android on the eMMC)

The stock loader ignores the SD card, so replace **only the first stage of the loader** on the eMMC with the mainline one (the idbloader from `u-boot-rgxx3`).
The Android partitions and Android's U-Boot (eMMC sector 16384) stay, and you pick what boots:

| how you power on | what boots |
|---|---|
| hako SD card inserted, nothing held | hako |
| **holding volume up** (let go after 2-3 seconds) | Android |
| no SD card | Android |

```mermaid
flowchart TD
    ROM["boot ROM"] --> SPL["eMMC sector 64: mainline TPL + SPL<br>(idbloader from u-boot-rgxx3)"]
    SPL -->|"SD card, no volume up"| SDU["SD sector 16384: mainline U-Boot"]
    SPL -->|"volume up held / no SD card"| EMU["eMMC sector 16384: Android's U-Boot<br>(Rockchip's 2017.09)"]
    SDU -->|"extlinux"| HAKO["hako"]
    EMU --> AND["Android"]
```

- With volume up held, the SPL skips the SD card and tells Android's U-Boot two things before starting it (patch `0011` of `u-boot-rgxx3`).
  One is "booted from the eMMC" (ATAG_BOOTDEV); without it that U-Boot looks for the SD card itself and boots hako.
  The other is the boot mode "normal"; without it, with a charger plugged in, it shows its charging screen and turns the screen off (a long press of power goes on).
- Not volume down: Android's U-Boot enters its download mode while volume down (which it calls KEY_VOLUMEUP) or F is held.

Write it from the stock loader's Loader mode (Linux PC):

1. Take the idbloader out of the `u-boot-rgxx3` .deb:

   ```sh
   dpkg-deb -x u-boot-rgxx3_*_arm64.deb uboot
   dd if=uboot/usr/lib/u-boot/rgxx3/u-boot-rockchip.bin of=idbloader.img bs=512 count=8128
   ```

   That is eMMC sectors 64-8191 (up to Android's first partition). After the TPL + SPL it is filled with 0xff, so the old loader
   (it has spare copies) goes too.
2. Power off, power on **holding F and volume down**, and connect the DC port to the PC. `rkdeveloptool list` shows `Loader`.
3. Save the old loader, then write the idbloader (after a human agrees):

   ```sh
   rkdeveloptool read 0 $((8192 * 512)) loader-area-before.bin   # length in bytes (Pine64's 1.32)
   rkdeveloptool write 64 idbloader.img
   rkdeveloptool reset
   ```

- Once it is there, update it from hako: `dd if=idbloader.img of=/dev/mmcblk0 bs=512 seek=64 conv=fsync`.
- `Creating Comm Object failed` from `rkdeveloptool` means no USB permission. Ubuntu's package gives the device to the `rkdeveloptool` group; add yourself to it.

## Reverting

- Android temporarily: volume up at power on, or boot without the SD card.
- Back to the stock loader: write sectors 64-8191 of the saved `loader-area-before.bin` back
  (from hako `dd if=loader-area-before.bin of=/dev/mmcblk0 bs=512 skip=64 seek=64 count=8128 conv=fsync`, or `rkdeveloptool write` in Loader mode).
  Writing `MiniLoaderAll.bin` from the manufacturer's update with `rkdeveloptool upgrade-loader` also works.
- If the eMMC loader is broken and nothing boots, the device is in MaskROM mode (no loader on the eMMC; `rkdeveloptool list` shows `Maskrom`).
  Send a loader to RAM with `rkdeveloptool boot MiniLoaderAll.bin`, then write as above.
- Android as a whole: unpack the manufacturer's update (RKFW format) and write each partition with `rkdeveloptool write` at the offsets in `parameter.txt`.

| Mode | How to get there | `rkdeveloptool list` |
|---|---|---|
| Loader (the stock loader's USB mode) | with the stock loader present, power on holding F + volume down | `Loader` |
| MaskROM (the ROM's USB mode) | no loader on the eMMC. With the mainline SPL written, F + volume down just boots normally | `Maskrom` |

## Checked on the RG353M

- Display, touch, pad (F is the home button), audio (headphones take over when plugged in), USB, GPU (panfrost), Wi-Fi.
- Join Wi-Fi with `iwctl station wlan0 connect "<SSID>"` (iwd keeps the passphrase in `/var/lib/iwd/` and reconnects by itself).
  RTL8821CS (rtw88 over SDIO); on 5GHz about 5MB/s from a Debian mirror.
- There are two USB-C ports: DC is USB device mode (network and serial to the PC), OTG is a USB host.
  Both work at once, so a device can sit on OTG while you ssh over DC.
  - Nothing used the OTG port's power (the RK817 OTG switch), so it was switched off at boot.
    The kernel 7.2.11-3 patch (`0002-rg353x-power-the-otg-port.patch`) makes it the supply of the host port's USB2 PHY.
  - A USB camera (UVC, Elecom UCAM-C520FBBK) connects at high speed and `v4l2-ctl` captures 1280x720 MJPEG (`uvcvideo` since 7.2.11-3).
  - Plugging a device into OTG while running can knock the DC link down to full speed and drop ssh (replugging the DC cable brings it back).
    With the device plugged in at boot both run at high speed.
  - USB audio (`snd-usb-audio`) is built into the kernel; the camera's microphone shows up as a sound card.
    USB-C earphones with a built-in DAC appear as a PipeWire output and play.
    `51-rg353m.conf` (rg353m-bsp 0.1.2) ranks USB and Bluetooth audio above the rk817, so plugging them in makes them the default output and unplugging moves it back.
- Details: `rg353m-bsp` and `u-boot-rgxx3` in the reference.

## Similar devices

Kernel, bsp and image definition follow the common steps in [chapter 4](4-new-boards.md). This section covers the boot side (U-Boot),
by how close the device is.

### The RGxx3 family (U-Boot as it is)

The U-Boot in `u-boot-rgxx3` (`anbernic-rgxx3-rk3566_defconfig`) tells these devices apart by an ADC value and puts the DTB name in the U-Boot variable `fdtfile`:

| Device | DTB |
|---|---|
| Anbernic RG353M | `rk3566-anbernic-rg353p.dtb` (same as the RG353P) |
| Anbernic RG353P / RG353PS | `rk3566-anbernic-rg353p.dtb` / `rk3566-anbernic-rg353ps.dtb` |
| Anbernic RG353V / RG353VS | `rk3566-anbernic-rg353v.dtb` / `rk3566-anbernic-rg353vs.dtb` |
| Anbernic RG503 | `rk3566-anbernic-rg503.dtb` |
| Anbernic RG ARC-D / ARC-S | `rk3566-anbernic-rg-arc-d.dtb` / `rk3566-anbernic-rg-arc-s.dtb` |
| Powkiddy RGB30 / RK2023 / RGB10MAX3 | `rk3566-powkiddy-rgb30.dtb` / `rk3566-powkiddy-rk2023.dtb` / `rk3566-powkiddy-rgb10max3.dtb` |

For these devices:

- U-Boot: use `u-boot-rgxx3` as it is, with the same `<binary>` line in the image definition.
- Kernel: the same `SOC=RK3566` kernel (it has all of ROCKNIX's RK3566 DTSes).
- bsp: copy `rg353m-bsp` and set `DTB=` in `/etc/default/<device>-esp` and `<device>-update-esp` to the name above
  (extlinux names the DTB with `fdt`, so U-Boot's `fdtfile` is not used). Adjust the pad input devices (`<device>-padmerge`),
  screen rotation and audio UCM to the device.
- The volume-up-for-Android patch assumes volume up on GPIO3_A7. The common RGxx3 DTS (`rk3566-anbernic-rgxx3.dtsi`) and the Powkiddy RK2023
  DTS have it there. For other devices fix `rgxx3_vol_up_held()`. Only the RG353M has been checked.
- Whether the stock Android loader reads the SD card, and whether Android's U-Boot reads the ATAG and boot mode the same way, has to be checked per device (per manufacturer firmware).

### Another family on RK3566 / RK3568

The U-Boot defconfig differs, so copy `packages/u-boot-rgxx3` to a new `u-boot-<family>`.

| What to change | How |
|---|---|
| defconfig in `debian/rules` | the device's one from mainline U-Boot's `configs/` |
| `patches/` | the ROCKNIX patches are for RGxx3. `0011` (volume up for Android) lives in the board file, so redo it for that device's board file |
| TPL (DDR init) and TF-A | same SoC: keep `rk3568_ddr_*.bin` and `PLAT=rk3568` |
| image definition | point the `<binary>` line at the new package's file; keep the first partition at 16MiB (sector 32768) or later |

### Another Rockchip SoC (RK3326, RK3588, ...)

- Kernel: add `kernel/soc/<SOC>.conf` ([chapter 4](4-new-boards.md)). If ROCKNIX has devices on that SoC, use its patches and DTSes as the base.
- U-Boot: change the rkbin DDR init for that SoC (`rk3326_ddr_*.bin`, `rk3588_ddr_*.bin`, ...) and TF-A's `PLAT=`. Some SoCs such as the RK3588 use rkbin's bl31 instead.
- The layout (idbloader at sector 64, U-Boot proper at 16384) is common to Rockchip SoCs.

### How to check

1. Boot a working distribution such as ROCKNIX from SD and take the baseline ([chapter 4](4-new-boards.md)). Note ROCKNIX's U-Boot config and patches too.
2. If it does not boot, first swap the SD card for a working distribution such as ROCKNIX to tell a device problem from an SD card problem.
   When it stops in the boot loader nothing shows on the screen, so narrow it down from how it differs from ROCKNIX's U-Boot (config and patches).
3. Start with the SD card only (do not touch the eMMC). Only for a device whose stock eMMC loader keeps it from booting from SD, consider "Next to Android" above.
   Before writing the eMMC, save its start (at least sectors 0-8191) with `rkdeveloptool read`.

> **Note: serial console**
> On the RG353M used for development we happened to find serial (UART2) pads on the board, soldered wires to them and
> connected a 3.3V USB serial adapter (1500000 baud). It shows all output of the TPL, SPL, U-Boot and kernel; that is how we saw
> that the stock loader ignores the SD card and that Android's U-Boot picks its boot device from the ATAG.
> It means opening the device and modifying the board, and may not be possible on every model or unit. The steps in this chapter work without it.

## Asking an agent (examples)

- "The RG353M does not boot from SD, but a ROCKNIX SD card does. Compare the config and patches of ROCKNIX's U-Boot with `u-boot-rgxx3`."
- "There is Android on the eMMC and I want to keep it. Take the idbloader out and show me what to save and the commands before writing."
- "I want to support the RG353V. From ROCKNIX's DTS, list how it differs from rg353m-bsp (DTB, pad, screen)."

Write the eMMC (`rkdeveloptool write`, `dd` to the eMMC) only after a human agrees.
