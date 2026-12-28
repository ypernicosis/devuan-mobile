# Estado do projeto — 28/12/2026

Resumo honesto do que está pronto, do que foi verificado no aparelho e do que ainda falta.
Aparelho alvo: **Motorola Moto G9 Power XT2091-4** (`cebu`, SM6115/Snapdragon 662, Adreno 610,
4 GB RAM, 128 GB eMMC, tela 720×1640 @ 280 dpi).

> **Situação atual: Linux-only funcionando no aparelho.** O Android foi removido do
> armazenamento interno (partições de sistema/dados descartadas via `blkdiscard`) e o
> celular inicia **direto pelo ABL da Motorola no kernel Linux mainline**, que monta o
> rootfs **Devuan 6 Excalibur + Phosh 0.46** em `userdata` e sobe a sessão gráfica com
> **display, backlight, touch e GPU Adreno 610 funcionando**. Sem U-Boot e sem Android.

## Matriz de suporte

| Camada | Estado | Observação / evidência |
|---|---|---|
| Fork `ypernicosis/devuan-mobile` de `devuan/arm-sdk` | ✅ | board `boards/motorola-cebu.sh`; `master` com commits do perfil cebu |
| Rootfs Devuan 6 Excalibur arm64, sem systemd | ✅ | `sysvinit-core` + `eudev` + `elogind` + `seatd`; `mobile/packages/rootfs.manifest` |
| Phosh 0.46 (phoc, phosh, phosh-osk-stub, gsd-*, greetd) | ✅ rodando no painel real | `docs/evidence/phone-phosh-live.png` (720×1640, capturado no próprio aparelho com `grim`); sessão via `extra/motorola-cebu/usr/local/bin/devuan-mobile-session` + `/etc/init.d/devuan-mobile-phosh` |
| Boot direto pelo ABL (Linux-only) | ✅ | `boot_b` com **boot.img v1** (`gzip(Image mainline) + DTB anexado`), `dtbo_a/b` apagados, `vbmeta_*` mínimas Linux, `boot_b` marcado *successful* no GPT — ver `docs/ABL.md` e `docs/evidence/phone-abl-boot-dmesg.log` |
| Kernel mainline 7.4.0-rc6 (`valpackett/linux-qclaptops`, base `b97bcfe6f` + patches DSBJ) | ✅ | `build/kernel/{Image,Image.gz,kernel.config,sm6115-motorola-cebu-dsbj.dtb}`; `uname -r` = `7.4.0-rc6-next-20261207-...-aarch64` |
| Painel FocalTech **FT8006S** (DSBJ) via DRM/DSI + backlight AW99703 | ✅ | `kernel/cebu-dsbj/000{1,2,3}`; dmesg: `msm_dpu ... bound 5e94000.dsi`, `Initialized msm`, `fb0: msmdrmfb`; backlight `aw99703-backlight` (2047); lock screen visível no painel; LCDB (`pmi632_lcdb_ldo/ncp`) habilitado (`CONFIG_REGULATOR_QCOM_LCDB=y`) |
| Console cedo em framebuffer (`simpledrm` no framebuffer do bootloader) | ✅ | `simpledrm ... chosen:framebuffer@5c000000`, `Console: switching to colour frame buffer device 90x102` |
| Touchscreen FocalTech **FT8006S_AA SPI** mainline | ✅ | `kernel/cebu-dsbj/0004`: protocolo **SPI v1.1.1** (o mesmo da downstream), MISO do SPI0 com pull-up, pino 66 reset / 67 IRQ, firmware `focaltech_ts_fw_dsbj.bin` no initramfs e em `/lib/firmware`; dmesg: `downloading 52028 bytes of firmware to PRAM`, `firmware running`, `FocalTech FT8006S_AA touchscreen ready`, `input: fts_ts ... input0`; toque confirmado pelo usuário na tela do Phosh |
| GPU Adreno 610 (zap shader + SQE) | ✅ | `a610_zap.mbn` (14.384 B, squash via `pil-squasher` de `a610_zap.mdt` + `a610_zap.b00..b02` extraídos de `modem_b`) em `/lib/firmware/qcom/sm6115/Motorola/cebu/` + `qcom/a630_sqe.fw`; dmesg sem erro de `adreno_load_gpu`; Phoc/Phosh rodando com renderização GL (sem `WLR_RENDERER=pixman`) |
| USB gadget ACM + ECM | ✅ | `ttyGS0` (`/dev/cu.usbmodem*` no macOS) + `usb0` (`192.168.7.1/24`; o macOS reconhece como interface `cebu bring-up` e atribui `169.254.x.x/16`) |
| SSH e console no Devuan bootado | ✅ | getty em `ttyGS0` e `sshd`; login `devuan`/`devuan` (root `toor`); SSH por IPv6 link-local (`fe80::...%en8`) via USB; rede USB também serve para transferir arquivos (`scp`/stream) |
| eMMC HS200 e rootfs interno | ✅ | `mmc0: new HS200 MMC card`, `mmcblk0` 116 GiB; `userdata` = ext4 4 GiB `LABEL=devuan-rootfs` (rootfs ocupa os primeiros 4 GiB; cauda descartada) |
| Remoção completa do Android | ✅ | `boot_a`, `dtbo_a`, `dtbo_b`, `recovery_a/b`, `metadata`, `misc`, `super` descartados (`blkdiscard`, leitura retorna zeros); cauda da `userdata` descartada; `vbmeta_a/b` e `vbmeta_system_a/b` substituídas por vbmeta mínima válida (sem descritores Android); partições de firmware/calibração preservadas (`modem_a/b`, `dsp_*`, `bluetooth_*`, `persist`, `fsg`, `modemst*`, `devinfo`, `abl/xbl/tz/hyp/...`) |
| Slot A/B sem esgotar tentativas | ✅ | atributos GPT de `boot_b`: prioridade 3, active, retry 7, successful, não-unbootable; conferido após reboot (não decrementa); script `mobile/scripts/mark-boot-successful.py` |
| Wi-Fi / Bluetooth (WCN3990) | ⏳ | ainda não iniciado; requer firmware (`wlanmdsp.mbn` etc. em `modem_b/image`), remoteproc MPSS/GLINK e userspace (`rmtfs`, `tqftpserv`, `pd-mapper`, `iwd`/NetworkManager) |
| Modem / telefonia / áudio / câmera / sensores | ⏳ | firmware/calibração preservados nas partições (`modem_b/image` tem 181 arquivos, `adsp.mdt`, `modem.mdt`, etc.); falta portar remoteproc/APR/ALSA e SSC |
| Bateria / carga (QGauge + charger SMB5 do PMI632) | ✅ | `CONFIG_BATTERY_QCOM_QG=y` + `CONFIG_NVMEM_SPMI_SDAM=y` + patch 0005 (status pela corrente) + patch 0006 (suporte SMB5 no `qcom_smbx`, charger `pm8150b-charger`); UPower/Phosh mostram **52% carregando**, ~2,9 W, ~4,5 h para 100%; `qcom-qg` `current_now` +0,72→0,95 A, tensão 3,89→4,00 V (`docs/evidence/phone-battery-charging.txt`) |
| Suspensão (`s2idle`/deep) | ⏳ | sem driver/validação de suspensão; não usar suspensão automática ainda |

## Evidências no repositório

- `docs/evidence/phone-phosh-live.png` — screenshot real do Phosh 720×1640 capturado no
  aparelho (lock screen, rodando com kernel mainline + DRM + touch + GPU).
- `docs/evidence/phone-abl-boot-dmesg.log` — `dmesg` completo de um boot direto pelo ABL
  (initramfs → LCDB/DRM/DSI, backlight, touch com firmware, eMMC, GPU, ext4 rootfs).
- `docs/evidence/phone-chroot-phosh-headless.png` — evidência histórica do protótipo chroot.
- `docs/evidence/touch-test.log` — evidência histórica do touch no kernel Android.

Dados de identificação do aparelho: serial `0072096590`, slot ativo `_b`, bootloader
`MBM-3.0-cebu_retail-5a987d919e9-221115`, GPU `a610`, painel DSBJ FT8006S.

## Reprodução (resumo; detalhes em `docs/INSTALL.md`, `docs/ABL.md`, `docs/SWITCH-OS.md`)

1. `mobile/scripts/build-kernel.sh` → `Image`, `Image.gz`, DTB.
2. `mobile/scripts/extract-vendor-firmware.sh` → `focaltech_ts_fw_dsbj.bin` +
   `a610_zap.mbn` (squash do `modem_b` com `pil-squasher`) em `build/firmware/vendor/`.
3. `mobile/scripts/build-initramfs.sh` (inclui o firmware no initramfs).
4. `mobile/scripts/build-bootimg.sh` → **boot.img v1** (`gzip(Image)+DTB` anexado).
5. `mobile/scripts/make-rootfs-image.sh --sparse` → rootfs ext4 4 GiB `devuan-rootfs`.
6. `mobile/scripts/make-linux-vbmeta.sh` → `vbmeta-linux-64k.img` mínima.
7. No aparelho (fastboot do ABL): gravar `boot_b`, zerar `dtbo_a/b`, `--set-active=b`,
   reiniciar no initramfs; pelo console USB/ECM transferir o rootfs e gravar em `userdata`.
8. Já no Devuan (root): `mobile/scripts/ondevice-wipe-android.sh --vbmeta-linux ...` e
   `python3 mobile/scripts/mark-boot-successful.py`; reiniciar.

## Próximos passos

Levantamento detalhado dos drivers/firmwares/userspace que faltam: [`docs/DRIVERS.md`](DRIVERS.md).

1. Wi-Fi/Bluetooth (WCN3990) e modem/telefonia (MPSS + IPA/rmtfs/tqftpserv).
2. Áudio (ADSP/APR/ALSA) e sensores (SSC).
3. Câmera, suspensão (`s2idle`/deep), controle térmico/limites finos de carga e rotação.
4. Empacotar imagem final de release (boot.img, rootfs sparse, checksums) e limpar
   artefatos de teste.
