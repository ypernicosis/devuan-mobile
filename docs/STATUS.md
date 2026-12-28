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
| eMMC HS200 e rootfs interno | ✅ | `mmc0: new HS200 MMC card`, `mmcblk0` 116 GiB; `userdata` = ext4 `LABEL=devuan-rootfs` expandido online com `resize2fs` para os 104 GiB da partição (antes 4 GiB); **instalação limpa validada em 28/12** (rootfs gerado nativamente no celular com debootstrap + overlay, 981 pacotes, gravado pelo initramfs/console USB; sistema sem systemd) |
| Remoção completa do Android | ✅ | `boot_a`, `dtbo_a`, `dtbo_b`, `recovery_a/b`, `metadata`, `misc`, `super` descartados (`blkdiscard`, leitura retorna zeros); cauda da `userdata` descartada; `vbmeta_a/b` e `vbmeta_system_a/b` substituídas por vbmeta mínima válida (sem descritores Android); partições de firmware/calibração preservadas (`modem_a/b`, `dsp_*`, `bluetooth_*`, `persist`, `fsg`, `modemst*`, `devinfo`, `abl/xbl/tz/hyp/...`) |
| Slot A/B sem esgotar tentativas | ✅ | atributos GPT de `boot_b`: prioridade 3, active, retry 7, successful, não-unbootable; conferido após reboot (não decrementa); script `mobile/scripts/mark-boot-successful.py` |
| Wi-Fi (WCN3990 via `ath10k_snoc`) | ✅ | drivers embutidos; firmware no rootfs: `wlanmdsp.mbn` + `wlan/bdwlan_cebu_ipa.bin` (vendor), `ath10k/WCN3990/hw1.0/firmware-5.bin` (pacote `firmware-atheros`) e `board-2.bin` gerado de `bdwlan_cebu_ipa.bin` com `ath10k-bdencoder` (nome `bus=snoc,qmi-board-id=ff,qmi-chip-id=120,variant=Motorola_cebu`, no overlay); `wpasupplicant` + `wireless-regdb` e `regulatory.db` upstream no initramfs; `wlan0` conecta sozinho (~20 s), MAC da cmdline aplicado por `devuan-mobile-radio-fixup.sh` (`0c:ec:8d:ca:cc:49`); hora acertada por NTP após a rede subir |
| Bluetooth (WCN3950) | ✅ (pareamento/A2DP/HFP a testar com aparelho) | patch DTS 0008 `qcom,wcn3950-bt` + pinctrl UART3 (0007) + `local-bd-address` (0014: `0C:EC:8D:CA:CC:48`); firmware `qca/cmbtfw12.tlv` + `qca/cmnv12.bin` (extraídos da partição `bluetooth_b`, no overlay) e `rmtfs`/`tqftpserv`/`libqrtr` no overlay; `devuan-mobile-radio-fixup.sh` refaz o bind do serdev depois do Wi-Fi e sobe o `bluetoothd` — **`hci0 UP RUNNING`, `Powered: yes`, BD Address correto ~30–33 s após o boot**; scan BLE/BR funciona. Como o BT sobe depois da sessão, o WirePlumber não registrava `org.bluez.Media1` (A2DP/HFP): a sessão agora usa loop de respawn do WirePlumber + `devuan-mobile-bt-audio` (reinicia o WP quando o hci0 fica UP) — `Media1` presente; parear fone/headset e testar A2DP/HFP/BLE fica para quando houver dispositivo (PipeWire 1.4 com `libspa-0.2-bluetooth`; HFP pode exigir `ofono`) |
| Modem / telefonia (MPSS) | 🟡 parcial | `CONFIG_QCOM_*`/QRTR/GLINK embutidos; `adsp.mbn`/`cdsp.mbn`/`modem.mbn` squashados; `rmtfs` + `tqftpserv` (overlay) sobem via `/etc/init.d/devuan-mobile-msm`; `remoteproc0/1/2 = running`; `qrtr-lookup` (overlay/pacote `qrtr-tools`) lista UIM/NAS/WDS/DMS/UIM/etc. **Atenção:** no rootfs limpo o `modemmanager` é o 1.24.0 do repositório (o patch `0001-base-modem-allow-qcom-soc-without-net-port.patch` não é aplicado pelo `build-rootfs.sh`; remontar o MM com o patch é pendência — sem SIM não afeta Wi-Fi/BT). Sem SIM o UIM responde `no-atr-received`/`No card found` e o modem não ativa; **dados móveis ainda precisam do IPA do SM6115** |
| Áudio (LPASS + WCD937x + AW88258 + Q6Voice) | ✅ (voz pendente de SIM) | patches 0009–0013: RX/TX/VA macros + 2 SoundWire (swr0/svr1 com `qcom,clock-stop-not-supported`), codec WCD937x, **UCM `sm4250`** (Earpiece, Headphones, Speaker, Mic, HeadsetMic) e PipeWire/WirePlumber iniciados na sessão; **reprodução** (ouvido/fone/alto-falante AW88258 pelo MI2S primário, -18 dB) e **captura** (mic interno/headset, arecord/pw-record) testadas; falha só o áudio de chamada (depende de SIM) — ver [`docs/AUDIO.md`](AUDIO.md) |
| Sensores (SSC no ADSP) | ✅ | `hexagonrpcd` (fork `FadyAckad/hexagonrpc sp11-sensors` com escrita de registro) + `libssc` 0.4.4 + `iio-sensor-proxy` 3.9 com SSC + dados do estoque (`sns_reg_config`, 52 configs, registro da `persist`, `socinfo`); **acelerômetro, luz e proximidade** via D-Bus `net.hadess.SensorProxy`; regra polkit do grupo `netdev` libera `claim-sensor` (o Phosh reivindica o acelerômetro sem `AccessDenied`); regra udev do `fastrpc-adsp` aplica `ACCEL_MOUNT_MATRIX="-1, 0, 0; 0, -1, 0; 0, 0, 1"` (sensor girado 180°; `monitor-sensor` mostra `orientation: normal`) — rotação física a confirmar pelo usuário — ver [`docs/SENSORS.md`](SENSORS.md) |
| GPS/GNSS (QMI LOC via QRTR) | 🟡 AP-side OK, fix físico a validar | `gnss-bridged` (Rust, `spoorun/gnss-linux-bridge`, compilado no celular) conversa com o Location service (QMI service 16, node 0, porta 98): desbloqueia o motor, registra como client-type 1, baixa/injeta XTRA (168 h) e recebe NMEA a 1 Hz; `test-session 1` rodou 60 s sem fix (indoor, 0 satélites). `gnss-bridged run` sobe pelo `/etc/init.d/devuan-mobile-msm` (setsid) e serve `/run/gnss-bridged/nmea.sock` (root:geoclue 0660); GeoClue configurado com `[network-nmea] nmea-socket=/run/gnss-bridged/nmea.sock` e `[modem-gps] enable=false` (drop-in `/etc/geoclue/conf.d/50-gnss-bridged.conf`). Falta testar em céu aberto com app de mapas |
| Impressão digital (FPC1020) | ⏳ | sensor SPI FPC1020 (stock DT: `fpc,fpc1020`, IRQ GPIO 65, reset GPIO 104, power GPIO 106; barramento SPI a identificar — provavelmente QUP SPI com pinos que podem estar protegidos pelo TEE). Não há driver mainline nem driver libfprint para FPC1020 SPI (só USB/MOC); precisa de driver SPI no kernel + integração libfprint/fprintd (ou usar o SPI via `spidev` e driver userspace). Projeto grande, não iniciado |
| Botões, brilho e tela | ✅ (físico a validar) | **Volume+** (gpio-keys PM6125 gpio5, KEY_VOLUMEUP), **Volume−** (PMIC resin, KEY_VOLUMEDOWN), **Power** (pm8941_pwrkey, KEY_POWER, com wakeup habilitado) e **Assistente** (KEY_LEFTMETA) após habilitar `CONFIG_POWER_RESET_QCOM_PON=y`; brilho `aw99703-backlight` 0..2047; volume pelo `gsd-media-keys` + PipeWire; **apagar/acender tela** funciona via `org.gnome.ScreenSaver.SetActive` (D-Bus do Phosh; `dpms` do DRM vai a Off/On). O idle automático do Phosh/gsd-power **não funciona** sem `gnome-session` (falta o `org.gnome.SessionManager`/`GnomeIdleMonitor`), então não há apagamento automático nem suspensão automática por enquanto; `phosh-rotation-manager` também recebe `AccessDenied` ao reivindicar o acelerômetro (polkit — ver Sensores) |
| Vibração e flash LED | ✅ (físico confirmado 28/12) | **Vibração:** `CONFIG_INPUT_PM8XXX_VIBRATOR=y`, nó `pmi632_vib` (pmic@3); registra `/dev/input/event0` `pm8xxx_vib_ffmemless` (FF_RUMBLE); `fftest` (EVIOCSFF/EV_FF, 1,5 s) — **vibrou (confirmado pelo usuário)**. **Flash LED:** DTS `led-controller@d300` no `pmic@3` (patch 0018) + `leds-qcom-flash` aceitando o subtipo 3ch `0x05` do PMI632 (patch 0019); registra `/sys/class/leds/white:flash` (`brightness`/`flash_strobe`); `brightness=255` por 3 s — **LED acendeu (confirmado pelo usuário)**; o PMI632 tem boost próprio no charger (`schgm-flash@a600`/`FLASH_ACTIVE`) que o mainline ainda não programa, então o brilho máximo real pode ser maior com esse driver |
| Painel / tela | ✅ (com ressalva) | Renderização e backlight OK (screenshot do Phosh 720×1640, `dpms` On/Off via `org.gnome.ScreenSaver.SetActive`, `aw99703` 0..2047). **Ressalva:** após um desligamento/religamento em que o ABL sobe com `androidboot.mode=charger`/`bootreason=charger`, a tela ficou física e totalmente preta mesmo com o Phosh renderizando (screenshot OK, `dpms=On`, brilho 2047, reguladores LCDB ligados); um reboot normal fez a tela voltar. Se acontecer de novo, reiniciar o aparelho |
| Câmera / vídeo (Venus) | 🟡 CAMSS/CCI portados; sensores faltam | patches 0020/0021: CAMSS SM6115 (CSIPHY/CSID/VFE, CSIPHY 3ph, VFE) + CCI + nós DTS no `sm6115.dtsi`/`cebu.dtsi` (porta do Moto G10, `capri-7.3.6` commit `8bb3db1a`); kernel compilado **nativamente no celular** (Rust/gnss e kernel no cebu) e bootado: `/dev/media0`, `/dev/video0..`, `/dev/i2c-0..2`, drivers `qcom-camss` e `i2c-qcom-cci` ativos. **Faltam** os drivers dos 4 sensores (OV64B principal, OV02B10, OV02B1B, OV16A1Q — nenhum tem driver mainline), o DTS de regulators/pinctrl/MCLK de cada sensor e o app de câmera (libcamera/Megapixels); `venus.mbn` (decode vídeo) segue não testado |
| Bateria / carga (QGauge + charger SMB5 do PMI632) | ✅ | `CONFIG_BATTERY_QCOM_QG=y` + `CONFIG_NVMEM_SPMI_SDAM=y` + patch 0005 (status pela corrente) + patch 0006 (suporte SMB5 no `qcom_smbx`, charger `pm8150b-charger`); UPower/Phosh mostram **52% carregando**, ~2,9 W, ~4,5 h para 100%; `qcom-qg` `current_now` +0,72→0,95 A, tensão 3,89→4,00 V (`docs/evidence/phone-battery-charging.txt`) |
| Suspensão (`s2idle`) | 🟡 funciona manual, auto desligada | `s2idle` funciona via `loginctl suspend`/elogind: hook `/etc/elogind/system-sleep/50-usb-gadget.sh` desconecta o UDC antes de dormir (com o gadget conectado `dwc3_gadget_run_stop` estoura timeout e o suspend falha com -EAGAIN) e reconecta no resume; o patch 0015 restaura a seleção de clock UTMI no `dwc3-qcom-legacy` (QSCRATCH perde contexto; sem ele o gadget não volta: `failed to enable ep0out`); patch 0016 torna as esperas do fastrpc `TASK_FREEZABLE` (sensores não travam o freezer). RTC `wakealarm` acorda; Wi-Fi, BT, sensores e áudio voltam; regra polkit libera suspend/reboot/poweroff para o grupo `netdev`. **Suspensão automática removida a pedido** (sem `gnome-session` o gsd-power/Phosh não detectam idle; um vigia próprio com evdev foi testado mas ficou instável e removido). Botão Power como wake source está configurado (confirmar fisicamente). Hora: o RTC do PMIC não guarda hora (o SPMI do PMIC bloqueia escrita no RTC com EPERM); `fake-hwclock` restaura no boot (udev 85-hwclock mascarado) e NTP acerta após a rede |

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
2. **Rootfs final e instalação limpa (100% no celular, sem Docker/Colima) — FEITO
   28/12**: a `userdata` foi expandida online para 104 GiB; o celular gerou o rootfs com
   `ROOT=... BUILD=... ./mobile/scripts/build-rootfs.sh` + `mkfs.ext4 -d` e a imagem
   (1,2 GB gz) foi gravada pelo console USB do initramfs (`send_tcp.py`). O overlay
   agora inclui tudo o que só existia no rootfs antigo: UCM, PipeWire na sessão,
   sensores, firmware do amp, `rmtfs`/`tqftpserv`/`qrtr-lookup` + `libqrtr`, firmware
   `qca/` + `ath10k/WCN3990/hw1.0/{board-2.bin,firmware-5.bin}`, `wireless-regdb`,
   `fake-hwclock`/`ntpsec-ntpdate`, hook de suspend do elogind, regra polkit (netdev:
   suspend/reboot/poweroff/SensorProxy/inhibit), regra udev da matriz do acelerômetro,
   `wpasupplicant`, `firmware-atheros`, `qrtr-tools` nas listas e senha `devuan/1234`.
   Validado no boot limpo: Wi-Fi, BT (`UP RUNNING`, BD correto), sensores, áudio
   (`pw-play`/`pw-record`), `s2idle`, flash e vibração. Pendência: o `modemmanager` do
   rootfs limpo ficou sem o patch `0001-base-modem-allow-qcom-soc-without-net-port.patch`
   (remontar o pacote com o patch no rootfs/build, como no rootfs anterior).
3. **Suspensão automática / idle do Phosh**: o `s2idle` manual funciona (ver tabela),
   mas sem `gnome-session` o Phosh/gsd-power não têm `GnomeIdleMonitor`/idle: a tela não
   apaga sozinha e não há auto-suspend. Próximo passo é rodar o `gnome-session` (ou um
   cliente do `org.gnome.Mutter.IdleMonitor` do Phosh) e reabilitar o auto-suspend com um
   timeout seguro; depois avaliar suspensão durante chamadas/rede e consumo.
4. **Câmera** (CAMSS SM6115 + sensores do cebu; OV64B/OV02B10/OV16A1Q/S5K4H7) — maior
   projeto restante; o kernel do Moto G10 (`capri-7.3.6`, commit `8bb3db1a`) já tem
   CAMSS SM6115 + `s5k4h7`/`s5kgm1st`/`dw9719` como referência.
5. **Flash/vibração — confirmados fisicamente em 28/12** (`pm8xxx_vib_ffmemless` vibra;
   `white:flash` acende). Opcional: implementar o boost do PMI632 (`schgm-flash@a600` /
   `FLASH_ACTIVE` no charger) para brilho máximo real do flash/torch.
6. **Botões de volume/brilho e rotação**: conferir atalhos do Phosh (`gsd-media-keys`),
   slider de brilho AW99703 e rotação automática (matriz de montagem do acelerômetro) com
   o aparelho na mão.
7. Validar/opcional: sessão **Sxmo** ultra-leve e/ou flavor Maemo Leste/Hildon.
