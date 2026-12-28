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
| Wi-Fi (WCN3990 via `ath10k_snoc`) | ✅ | drivers embutidos; firmware `wlanmdsp.mbn`/`bdwlan_cebu_ipa.bin`; `wlan0` conecta sozinho (~20 s); MAC da cmdline aplicado por `devuan-mobile-radio-fixup.sh` (`0c:ec:8d:ca:cc:49`); `wireless-regdb` instalado e `regulatory.db` (upstream, no initramfs) carrega sem erro; hora acertada por NTP após a rede subir |
| Bluetooth (WCN3950) | ✅ | patch DTS 0008 `qcom,wcn3950-bt` + pinctrl UART3 (0007) + `local-bd-address` (0014: `0C:EC:8D:CA:CC:48`, o kernel aplica via `QCA_SET_BDADDR`); `devuan-mobile-radio-fixup.sh` refaz o bind do serdev depois do Wi-Fi e sobe o `bluetoothd` — **`hci0 UP RUNNING` e `Powered: yes` ~30–33 s após o boot**, sem `btmgmt` (log em `/var/log/devuan-mobile-radio-fixup.log`) |
| Modem / telefonia (MPSS) | 🟡 parcial | `CONFIG_QCOM_*`/QRTR/GLINK embutidos; `adsp.mbn`/`cdsp.mbn`/`modem.mbn` squashados; `rmtfs` + `tqftpserv` sobem via `/etc/init.d/devuan-mobile-msm`; `remoteproc0/1/2 = running`; `qrtr-lookup` lista UIM/NAS/WDS/DMS/UIM/etc. **ModemManager 1.24.0 remontado com o patch `mobile/packages/patches/0001-base-modem-allow-qcom-soc-without-net-port.patch`** (exceção `qcom-soc` sem net port, inspirado no meta-qcom): agora o MM cria o `modem0` e conversa com UIM/DMS; sem SIM inserido o UIM responde `no-atr-received`/`No card found` nos dois slots e o modem não ativa (com SIM deve expor SIM/SMS/ligações) — falta testar com chip. **Dados móveis ainda precisam do IPA do SM6115** (nó DTS + `ipa_data` + rmnet) |
| Áudio (LPASS + WCD937x + AW88258 + Q6Voice) | ✅ (voz pendente de SIM) | patches 0009–0013: RX/TX/VA macros + 2 SoundWire (swr0/svr1 com `qcom,clock-stop-not-supported`), codec WCD937x, **UCM `sm4250`** (Earpiece, Headphones, Speaker, Mic, HeadsetMic) e PipeWire/WirePlumber iniciados na sessão; **reprodução** (ouvido/fone/alto-falante AW88258 pelo MI2S primário, -18 dB) e **captura** (mic interno/headset, arecord/pw-record) testadas; falha só o áudio de chamada (depende de SIM) — ver [`docs/AUDIO.md`](AUDIO.md) |
| Sensores (SSC no ADSP) | ✅ | `hexagonrpcd` (fork `FadyAckad/hexagonrpc sp11-sensors` com escrita de registro) + `libssc` 0.4.4 + `iio-sensor-proxy` 3.9 com SSC + dados do estoque (`sns_reg_config`, 52 configs, registro da `persist`, `socinfo`); **acelerômetro, luz e proximidade** via D-Bus `net.hadess.SensorProxy` (`monitor-sensor`/`ssccli`); rotação automática do Phosh habilitada (matriz de montagem a validar) — ver [`docs/SENSORS.md`](SENSORS.md) |
| Botões, brilho e rotação | ✅ (rotação a validar) | **Volume+** (gpio-keys PM6125 gpio5, KEY_VOLUMEUP), **Volume−** (PMIC resin, KEY_VOLUMEDOWN), **Power** (pm8941_pwrkey, KEY_POWER) e **Assistente** (KEY_LEFTMETA) presentes como dispositivos de entrada após habilitar `CONFIG_POWER_RESET_QCOM_PON=y` (o driver PON era `=m` e não carregava, então pwrkey/resin não existiam); brilho `aw99703-backlight` 0..2047 (testado 500); volume pelo `gsd-media-keys` + PipeWire (sessão); rotação automática via acelerômetro/iio-sensor-proxy (matriz de montagem a validar com o aparelho na mão) |
| Câmera / vídeo (Venus) | ⏳ | CAMSS SM6115 + drivers dos sensores (OV64B/OV02B10/OV16A1Q/S5K4H7); `venus.mbn` pronto para o codec de vídeo (driver `VIDEO_QCOM_VENUS=y`) |
| Bateria / carga (QGauge + charger SMB5 do PMI632) | ✅ | `CONFIG_BATTERY_QCOM_QG=y` + `CONFIG_NVMEM_SPMI_SDAM=y` + patch 0005 (status pela corrente) + patch 0006 (suporte SMB5 no `qcom_smbx`, charger `pm8150b-charger`); UPower/Phosh mostram **52% carregando**, ~2,9 W, ~4,5 h para 100%; `qcom-qg` `current_now` +0,72→0,95 A, tensão 3,89→4,00 V (`docs/evidence/phone-battery-charging.txt`) |
| Suspensão (`s2idle`/deep) | ⏳ | ainda sem driver/validação de suspensão; não usar suspensão automática. Hora: RTC do PMIC não seta (`RTC_SET_TIME` ENODEV); `fake-hwclock` restaura no boot (udev 85-hwclock mascarado) e NTP acerta após a rede |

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
   Para o Wi-Fi, copiar também `regulatory.db` e `regulatory.db.p7s` **upstream**
   (do pacote `wireless-regdb`: `/lib/firmware/regulatory.db-upstream` e
   `.p7s-upstream`) para `build/firmware/vendor/` (vão no initramfs).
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

1. **Quando houver chip SIM**: testar SMS/ligações e áudio de voz (`VoiceMMode1`);
   **IPA do SM6115** (DTS + `ipa_data` + `rmnet`) para dados móveis/4G.
2. **Gerar imagem final** (`mobile/build.sh all`): o overlay já leva UCM, PipeWire na
   sessão, sensores (hexagonrpcd/libssc/iio-sensor-proxy), firmware do amp
   (`aw882xx_spk_reg.bin`), `wireless-regdb`, `fake-hwclock`/`ntpsec-ntpdate` e
   desabilita `alsa-utils`/`hwclock.sh`; validar instalação limpa e atualizar
   `rootfs.manifest`.
3. **Suspensão** (`s2idle`/deep) — protótipos no kernel do Moto G10 (`capri`:
   patches de `qcom-geni` suspend, WCN3950 IBS, charger watchdog) podem ser
   avaliados; rotação automática (matriz de montagem do acelerômetro) e térmico.
4. **Câmera** (CAMSS SM6115 + sensores do cebu) — maior projeto restante.
5. **Botões de volume/brilho**: conferir atalhos do Phosh (`gsd-media-keys`) com os
   botões físicos e o slider de brilho do backlight AW99703.
6. Validar/opcional: sessão **Sxmo** ultra-leve e/ou flavor Maemo Leste/Hildon.
