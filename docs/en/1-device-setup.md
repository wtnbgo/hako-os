# 1. Device setup

[日本語](../ja/1-実機の準備.md)

How to boot hako on a device and log in from the PC with ssh.
The boot loader side is completely different per SoC family, so it has its own chapters. First find your device's chapter below.

| Device | SoC | How it boots | Boot loader setup |
|---|---|---|---|
| Retroid Pocket Mini (V1) | Qualcomm SM8250 | ABL replaced with OpenABL, boots from the ESP on the SD card | [1a. Qualcomm devices](1a-qualcomm-setup.md) (EDL and OpenABL) |
| Anbernic RG 55G1 | Qualcomm SM4450 | same | [1a. Qualcomm devices](1a-qualcomm-setup.md) |
| Anbernic RG353M | Rockchip RK3566 | from the mainline U-Boot on the SD card (with Android on the eMMC, only its first stage is replaced) | [1b. Rockchip devices](1b-rockchip-setup.md) (U-Boot) |

Either way, **the built-in Android stays**. Holding volume up at power on starts Android.

## Overall flow

1. Prepare the boot loader (1a or 1b; a Rockchip device may need only the SD card)
2. Build the dev image and write it to a microSD card (this chapter)
3. Insert the SD card and boot, connect to the PC over USB, and log in with ssh (this chapter)

## Prepare the image and write it to SD

```bash
git clone --recursive https://github.com/wtnbgo/hako-os && cd hako-os
SOC=SM8250 kernel/build.sh                     # kernel .deb (once)
BOARD=rpmini bash scripts/build-image.sh dev   # → out/images/dev/rpmini-dev.img
```

| Device | `SOC=` | `BOARD=` | Image |
|---|---|---|---|
| Retroid Pocket Mini | `SM8250` (default) | `rpmini` (default) | `rpmini-dev.img` |
| Anbernic RG 55G1 | `SM4450` | `rg55g1` | `rg55g1-dev.img` |
| Anbernic RG353M | `RK3566` | `rg353m` | `rg353m-dev.img` (with U-Boot) |

- The first time, you need to set up the build environment (creating ELBE's initvm takes about 30 minutes). See "Build environment" in [reference.md](reference.md).
  The PC that builds the image runs Debian trixie (WSL2 also works).
- The dev image includes the ssh public key (`~/.ssh/id_*.pub`) of the PC that built it, for root.
- Write it with balenaEtcher or `dd`. Everything on the SD card is erased. Use 8GB or larger (the dev image is 7GiB and expands to fill the card on first boot).

## Boot and connect

1. Power off, insert the SD card and boot (what to do the first time is in the device's chapter; on Qualcomm devices, pick the device model in the OpenABL menu).
2. The launcher appears within a few seconds. On first boot, `/data` automatically expands to the end of the SD card.
3. Connect directly to the PC with USB-C and run `ssh root@192.168.7.2`. The PC side gets a 192.168.7.x address automatically.
   All devices use the same address, so log in to devices other than the Retroid Pocket Mini under another name (each has its own host key).

| Device | ssh | USB port |
|---|---|---|
| Retroid Pocket Mini | `ssh root@192.168.7.2` | USB-C |
| Anbernic RG 55G1 | `ssh -o HostKeyAlias=rg55g1 root@192.168.7.2` | USB-C |
| Anbernic RG353M | `ssh -o HostKeyAlias=rg353m root@192.168.7.2` | the one marked **DC** |

| Power key after boot | Result |
|---|---|
| Short press | Suspend (press again to wake) |
| Hold 5 seconds | Power off (also in the launcher settings) |

> Suspend is only a stopgap and does not save much battery (on the Retroid Pocket Mini the SoC does not reach its deep power state; see chapter 4 of the reference).
> Power off to keep the battery. The screen turns off by itself after a while without input ("Screen off after" in the settings).

## Devices not in the table

Combine the common steps in [4-new-boards.md](4-new-boards.md) (kernel, bsp, image definition) with "Similar devices"
at the end of 1a / 1b (boot loader side).

## Asking an agent (examples)

- "Go ahead with building the image in `docs/en/1-device-setup.md`. If there is no build environment, show me first what you will install."
- "I've written the SD card and booted. Log in with ssh and check hako-session, the launcher, the size of `/data`, and the network."

Write boot loaders or partitions only after a human agrees (1a / 1b each have their own notes).
