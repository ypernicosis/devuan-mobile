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
| Phosh 0.46 enxuto + apps móveis adaptativos | ✅ rodando no painel real | `docs/UI.md`; `docs/evidence/phone-phosh-live.png` (720×1640 via `grim`); sessão via `extra/motorola-cebu/usr/local/bin/devuan-mobile-session` + `/etc/init.d/devuan-mobile-phosh` (5 daemons `gsd-*`, `XDG_RUNTIME_DIR=/run/devuan-mobile`, ativação D-Bus corrigida); curadoria em `mobile/packages/mobile.list` (Portfolio, Loupe, Firefox + `firefox-esr-mobile-config`, Blackbox, Amberol, Papers, Clapper, GNOME Calculator; sem Nautilus/EOG/Epiphany/Console/lollypop/nm-applet) |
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
| Wi-Fi (WCN3990 via `ath10k_snoc`) | ✅ | drivers embutidos (`ATH10K_SNOC=y`, `CFG80211=y`, `MAC80211=y`); firmware `wlanmdsp.mbn`/`bdwlan_cebu_ipa.bin` (squash em `board-2.bin` com `variant=Motorola_cebu`); `wlan0` sobe, `nmcli device wifi list` enxerga e escaneia redes 2,4/5 GHz; MAC da cmdline aplicado por `devuan-mobile-radio-fixup.sh` (`0c:ec:8d:ca:cc:49`) |
| Bluetooth (WCN3950) | ✅ (fixup tardio) | chip reporta product `0x0f`/ROM `0x0102`/SoC `0x40070120` → patch DTS 0008 `qcom,wcn3950-bt` + pinctrl UART3 (patch 0007); carrega `qca/cmbtfw12.tlv` + `qca/cmnv12.bin`; `devuan-mobile-radio-fixup.sh` para/religa o bluetoothd, refaz o bind do serdev e aplica `BD_ADDR` de `androidboot.btmacaddr=` (`0C:EC:8D:CA:CC:48`) via `btmgmt public-addr`; `hci0 UP RUNNING`, `Powered: yes` (o mgmt pode ficar preso 1–5 min após o rebind; o script tenta até ~420 s de uptime, mas o bring-up automático ainda é intermitente — contorno verificado: `btmgmt public-addr 0C:EC:8D:CA:CC:48`) |
| Modem / telefonia (MPSS) | 🟡 parcial | `CONFIG_QCOM_*`/QRTR/GLINK embutidos; `adsp.mbn`/`cdsp.mbn`/`modem.mbn` squashados; `rmtfs` + `tqftpserv` sobem via `/etc/init.d/devuan-mobile-msm`; `remoteproc0/1/2 = running`; `qrtr-lookup` lista UIM/NAS/WDS/DMS/UIM/etc. **ModemManager 1.24.0 remontado com o patch `mobile/packages/patches/0001-base-modem-allow-qcom-soc-without-net-port.patch`** (exceção `qcom-soc` sem net port, inspirado no meta-qcom): agora o MM cria o `modem0` e conversa com UIM/DMS; sem SIM inserido o UIM responde `no-atr-received`/`No card found` nos dois slots e o modem não ativa (com SIM deve expor SIM/SMS/ligações) — falta testar com chip. **Dados móveis ainda precisam do IPA do SM6115** (nó DTS + `ipa_data` + rmnet) |
| Áudio (LPASS + WCD937x + Q6Voice) | 🟡 parcial | Patch DTS 0009 (macros RX/TX/VA, 2 SoundWire, `wcd9375`, Q6Voice, card `sm4250` via `sm8250.c`) + `devuan-mobile-audio-probe.sh` (re-probe tardio do `va_macro` após a corrida do voto de clock com o ADSP). **`card0 [Motorola Moto G9 Power]` registrada automaticamente (~20 s de uptime)**, PCMs MultiMedia1..3/VoiceMMode1 e jack de headset presentes; falta resolver o `write overflow` do SoundWire VA (a740000) no resume do codec, o amplificador AW882xx do alto-falante e a UCM — ver [`docs/AUDIO.md`](AUDIO.md) |
| Câmera / sensores / vídeo | ⏳ | CAMSS SM6115 + drivers de sensores (OV64B/OV02B10/OV16A1Q/S5K4H7) para a câmera; `libssc` + `sns_reg_config` para sensores; `venus.mbn` pronto para o codec de vídeo (driver `VIDEO_QCOM_VENUS=y`) |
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

Levantamento detalhado dos drivers/firmwares/userspace: [`docs/DRIVERS.md`](DRIVERS.md)
(parcialmente superado: Wi-Fi e Bluetooth já funcionam). Pesquisa e decisões de UI/apps:
[`docs/UI.md`](UI.md).

1. IPA do SM6115 (DTS + `ipa_data` + `rmnet`) para o ModemManager aceitar o modem
   (chamadas/SMS/dados móveis) — hoje o MPSS está de pé mas o MM recusa sem net port.
2. Áudio (DTS WCD937x/SWR/amplificador + UCM + `callaudiod`/`wys`) e sensores (`libssc`).
3. Câmera (CAMSS SM6115 + sensores), suspensão (`s2idle`/deep), rotação e térmico.
4. Validar/opcional: sessão **Sxmo** ultra-leve e/ou flavor Maemo Leste/Hildon.
5. Empacotar imagem final de release (boot.img, rootfs sparse com drivers/firmware/apps,
   checksums) e limpar artefatos de teste.
