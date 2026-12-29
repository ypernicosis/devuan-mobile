# Estado do projeto — 29/12/2026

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
| Phosh 0.46 enxuto + apps móveis adaptativos | ✅ rodando no painel real | `docs/UI.md` e [`docs/APPS.md`](APPS.md) (método de apps em camadas); `docs/evidence/phone-phosh-live.png` (720×1640 via `grim`); sessão via `extra/motorola-cebu/usr/local/bin/devuan-mobile-session` + `/etc/init.d/devuan-mobile-phosh` (5 daemons `gsd-*`, `XDG_RUNTIME_DIR=/run/devuan-mobile`, ativação D-Bus corrigida, `XDG_DATA_DIRS` com exports do Flatpak); apps nativos: Calls, Chatty, Contatos, Calendário, Relógios, Calculadora, Tempo, Mapas, Text Editor, Loupe, Papers, Clapper, Amberol, Blackbox, Firefox ESR + `firefox-esr-mobile-config`, Epiphany/WebKitGTK, Terminal `kgx` (`gnome-console`), `phosh-mobile-settings`; **interface em português** (`locales` + `locale-gen pt_BR.UTF-8` no build e na sessão), **teclado ABNT2** (`XKBLAYOUT=br` + dconf `('xkb','br')`), **fuso America/Sao_Paulo** (`/etc/localtime`), **relógio 24 h com data e dia da semana** e localização ligada via dconf (`docs/UI.md`); **PWAs padrão** (YouTube, WhatsApp Web, Instagram, Gmail, Google Maps) criados por `devuan-mobile-apps-setup` com launcher `org.gnome.Epiphany.WebApp_<id>.desktop` (nome = app-id do Epiphany, mais cópia no portal), perfil isolado + `.app`; Flatpak/Flathub configurado (`flatpak remote-info` OK) |
| Boot direto pelo ABL (Linux-only) | ✅ | `boot_b` com **boot.img v1** (`gzip(Image mainline) + DTB anexado`), `dtbo_a/b` apagados, `vbmeta_*` mínimas Linux, `boot_b` marcado *successful* no GPT — ver `docs/ABL.md` e `docs/evidence/phone-abl-boot-dmesg.log` |
| Kernel mainline 7.4.0-rc6 (`valpackett/linux-qclaptops`, base `b97bcfe6f` + patches DSBJ) | ✅ | `build/kernel/{Image,Image.gz,kernel.config,sm6115-motorola-cebu-dsbj.dtb}`; `uname -r` = `7.4.0-rc6-next-20261207-...-aarch64` |
| Painel FocalTech **FT8006S** (DSBJ) via DRM/DSI + backlight AW99703 | ✅ | `kernel/cebu-dsbj/000{1,2,3}`; dmesg: `msm_dpu ... bound 5e94000.dsi`, `Initialized msm`, `fb0: msmdrmfb`; backlight `aw99703-backlight` (2047); lock screen visível no painel; LCDB (`pmi632_lcdb_ldo/ncp`) habilitado (`CONFIG_REGULATOR_QCOM_LCDB=y`) |
| Console cedo em framebuffer (`simpledrm` no framebuffer do bootloader) | ✅ | `simpledrm ... chosen:framebuffer@5c000000`, `Console: switching to colour frame buffer device 90x102` |
| Touchscreen FocalTech **FT8006S_AA SPI** mainline | ✅ | `kernel/cebu-dsbj/0004`: protocolo **SPI v1.1.1** (o mesmo da downstream), MISO do SPI0 com pull-up, pino 66 reset / 67 IRQ, firmware `focaltech_ts_fw_dsbj.bin` no initramfs e em `/lib/firmware`; dmesg: `downloading 52028 bytes of firmware to PRAM`, `firmware running`, `FocalTech FT8006S_AA touchscreen ready`, `input: fts_ts ... input0`; toque confirmado pelo usuário na tela do Phosh |
| GPU Adreno 610 (zap shader + SQE) | ✅ | `a610_zap.mbn` (14.384 B, squash via `pil-squasher` de `a610_zap.mdt` + `a610_zap.b00..b02` extraídos de `modem_b`) em `/lib/firmware/qcom/sm6115/Motorola/cebu/` + `qcom/a630_sqe.fw`; dmesg sem erro de `adreno_load_gpu`; Phoc/Phosh rodando com renderização GL (sem `WLR_RENDERER=pixman`) |
| USB gadget ACM + ECM | ✅ | `ttyGS0` (`/dev/cu.usbmodem*` no macOS) + `usb0` (`192.168.7.1/24`; o macOS reconhece como interface `cebu bring-up` e atribui `169.254.x.x/16`) |
| SSH e console no Devuan bootado | ✅ | getty em `ttyGS0` e `sshd`; login `devuan`/`1234` (root `toor`; sudo pede `1234`); SSH por IPv6 link-local (`fe80::...%en8`) via USB; rede USB também serve para transferir arquivos (`scp`/stream) |
| eMMC HS200 e rootfs interno | ✅ | `mmc0: new HS200 MMC card`, `mmcblk0` 116 GiB; `userdata` = ext4 `LABEL=devuan-rootfs` 103,6 GiB; `/etc/init.d/devuan-mobile-resize` (S01, overlay) expande o rootfs automaticamente no boot se a partição for maior que o sistema de arquivos (antes era `resize2fs` manual); `/var/log/devuan-mobile-resize.log`; **instalação limpa validada em 28/12** (rootfs nativo no celular, 981 pacotes; o manifesto atual tem 975 pacotes no último build, já com Epiphany/Flatpak/Console/dconf-cli/iw/dnsmasq-base e agora `locales`; reconstrução limpa final ainda a validar); sistema sem systemd |
| Remoção completa do Android | ✅ | `boot_a`, `dtbo_a`, `dtbo_b`, `recovery_a/b`, `metadata`, `misc`, `super` descartados (`blkdiscard`, leitura retorna zeros); cauda da `userdata` descartada; `vbmeta_a/b` e `vbmeta_system_a/b` substituídas por vbmeta mínima válida (sem descritores Android); partições de firmware/calibração preservadas (`modem_a/b`, `dsp_*`, `bluetooth_*`, `persist`, `fsg`, `modemst*`, `devinfo`, `abl/xbl/tz/hyp/...`) |
| Slot A/B sem esgotar tentativas | ✅ | atributos GPT de `boot_b`: prioridade 3, active, retry 7, successful, não-unbootable; conferido após reboot (não decrementa); script `mobile/scripts/mark-boot-successful.py` |
| Wi-Fi (WCN3990 via `ath10k_snoc`) | ✅ | drivers embutidos; firmware no rootfs: `wlanmdsp.mbn` + `wlan/bdwlan_cebu_ipa.bin` (vendor), `ath10k/WCN3990/hw1.0/firmware-5.bin` (pacote `firmware-atheros`) e `board-2.bin` gerado de `bdwlan_cebu_ipa.bin` (variante `Motorola_cebu`); `wpasupplicant` + `wireless-regdb`; `wlan0` conecta sozinho, MAC da cmdline aplicado por `devuan-mobile-radio-fixup.sh`; **5 GHz OK** (conectado em 5745 MHz/canal 149, 80 MHz); `iw phy0` suporta managed/AP/monitor/P2P (bandas 2,4 e 5 GHz); **hotspot testado** (`nmcli device wifi hotspot …` → `activated`, rc=0, e volta ao perfil Omenas; `dnsmasq-base` instalado); `iw dev wlan0 get power_save` = on; `network-manager-config-connectivity-debian` para portal cativo; WPA3/SAE e throughput não testados com AP próprio |
| Bluetooth (WCN3950) | ✅ (pareamento/A2DP/HFP a testar com aparelho) | patch DTS 0008 `qcom,wcn3950-bt` + pinctrl UART3 (0007) + `local-bd-address` (0014: `0C:EC:8D:CA:CC:48`); firmware `qca/cmbtfw12.tlv` + `qca/cmnv12.bin` e `rmtfs`/`tqftpserv`/`libqrtr` no overlay; `hci0 UP RUNNING`, `Powered: yes`, scan BLE/BR funciona. O `devuan-mobile-bt-audio` agora espera `UP RUNNING` **e** `org.bluez.Adapter1 Powered=true`, reinicia o WirePlumber, confere `org.bluez.Media1` e repara depois do resume (log em sessão); no boot pós-kernel `Media1=1` com WirePlumber 0.5.8/PipeWire 1.4 (`libspa-bluez5` tem HSP/HFP HF e AG nativos; `ofono` provavelmente não é necessário). Falta só parear fone/headset e testar A2DP/HFP/BLE com aparelho físico (usuário sem dispositivo no momento) |
| Modem / telefonia (MPSS) | 🟡 parcial — **crash do Wi‑Fi corrigido**; telefonia/dados ainda não | `CONFIG_QCOM_*`/QRTR/GLINK embutidos; `adsp.mbn`/`cdsp.mbn`/`modem.mbn` squashados; `rmtfs` + `tqftpserv` (overlay) sobem via `/etc/init.d/devuan-mobile-msm`; `remoteproc0/1/2 = running`; `qrtr-lookup` lista UIM/NAS/WDS/DMS/etc. **Crash intermitente do modem corrigido** (`User-PD grace timer expired for wlan_process`, ~48 s em 4/5 boots): o root PD do MPSS arma um grace timer (~40 s) para o user PD `wlan_process` (ASID 1) e não recebia o registro a tempo; com `sleep 3` antes de `start_rproc adsp/cdsp/modem` + `/var/lib/tqftpserv/datablock` no init (overlay, sem rebuild de kernel) os boots ficaram limpos — **15/15 boots limpos consecutivos** sem os arquivos extras (10/10 com o init final + 5/5 D1; 20/20 incluindo o H1+H2), `wlan0` em 5 GHz em todos e `dmesg` final com 0 `grace timer expired`. Firmware vendor `wlanmdsp.mbn` HL.3.2.4 mantido (HL.2.0/3.3.7 do Debian crasharam); `ModemManager` 1.24.0 **ativo** (não é a causa do crash; continua sem o patch `0001-base-modem-allow-qcom-soc-without-net-port.patch` no build — sem SIM não afeta Wi‑Fi/BT). Detalhes/testes em [`docs/MODEM.md`](MODEM.md). Sem SIM o UIM responde `No card found` e o modem não ativa; **dados móveis ainda precisam do IPA do SM6115**. `tqftpserv` ainda rejeita `modem_pr/mcfg/configs/{mcfg_hw/mbn_hw.dig,mcfg_sw/mbn_sw.dig}` (ausentes no `modem_b`) e `rmtfs -r` rejeita escritas em `/readwrite` (`shob.bin`, `dhob.bin`, `ticf.bin`, `datablock/id_00`, `datablock/slid_00`, `mot_rfs/imei_sv`) |
| Áudio (LPASS + WCD937x + AW88258 + Q6Voice) | ✅ (voz pendente de SIM) | patches 0009–0013: RX/TX/VA macros + 2 SoundWire (swr0/svr1 com `qcom,clock-stop-not-supported`), codec WCD937x, **UCM `sm4250`** (Earpiece, Headphones, Speaker, Mic, HeadsetMic) e PipeWire/WirePlumber iniciados na sessão; **reprodução** (ouvido/fone/alto-falante AW88258 pelo MI2S primário, -18 dB) e **captura** (mic interno/headset, arecord/pw-record) testadas; falha só o áudio de chamada (depende de SIM) — ver [`docs/AUDIO.md`](AUDIO.md) |
| Sensores (SSC no ADSP) | ✅ | `hexagonrpcd` (fork `FadyAckad/hexagonrpc sp11-sensors` com escrita de registro) + `libssc` 0.4.4 + `iio-sensor-proxy` 3.9 com SSC + dados do estoque (`sns_reg_config`, 52 configs, registro da `persist`, `socinfo`); **acelerômetro, luz e proximidade** via D-Bus `net.hadess.SensorProxy`; a corrida de boot foi corrigida: `devuan-mobile-sensors-start.sh` espera o `ssccli --sensor proximity` responder antes de iniciar o `iio-sensor-proxy` (antes a proximidade sumia em alguns boots), e no boot pós-kernel os três aparecem (`Has proximity sensor (near: 0)`); regra polkit do grupo `netdev` libera `claim-sensor`; regra udev do `fastrpc-adsp` aplica `ACCEL_MOUNT_MATRIX="-1, 0, 0; 0, -1, 0; 0, 0, 1"` (sensor girado 180°; `monitor-sensor` mostra `tilt: face-up`); rotação física a confirmar pelo usuário — ver [`docs/SENSORS.md`](SENSORS.md) |
| GPS/GNSS (QMI LOC via QRTR) | 🟡 AP-side OK, fix físico a validar | `gnss-bridged` (Rust, `spoorun/gnss-linux-bridge`, compilado no celular) fala com o Location service (QMI service 16, node 0, porta 98), desbloqueia o motor, registra como client-type 1, injeta XTRA e serve NMEA 1 Hz em `/run/gnss-bridged/nmea.sock`; `gnss-bridged run` sobe pelo `/etc/init.d/devuan-mobile-msm` (setsid). **GeoClue**: Phosh é o agente GeoClue (`MaxAccuracyLevel=8`); `org.gnome.system.location enabled=true` nos padrões dconf (sistema e usuário `devuan`, gravado no build); apps liberados em `/etc/geoclue/conf.d/60-devuan-mobile-apps.conf` (`org.gnome.Maps`, `org.gnome.Weather`, `devuan-mobile-gps-test`; `firefox`/`epiphany` já no `geoclue.conf`); `devuan-mobile-gps-test` (script/atalho) consulta o GeoClue, o `gnome-maps` abre e o log do `gnss-bridged` mostra `engine on/searching` quando o GeoClue conecta (indoor: `engine: failed`, 0 satélites; fallback Wi‑Fi/IP do BeaconDB com precisão ~25 km). Falta o teste em **céu aberto** para o fix real e a precisão (30–120 s) |
| Impressão digital (FPC1020) | ⏳ não iniciado | Sensor traseiro FPC1020: IRQ GPIO65, reset GPIO104, enables de alimentação GPIO34 (3 V) e GPIO106 (1,8 V) (`bengal-guam-fps.dtsi`). O driver downstream só controla GPIO/IRQ — o SPI é acessado pelo TEE no Android e não está no DT; **QUP5 (gpio14-17) é o único grupo QUP livre** (candidato, a confirmar). Mainline não tem driver/libfprint para FPC1020 SPI em ARM; há driver comunitário (msm8996-mainline `fpc1020.c` e trabalho de subsistema+libfprint 2024) a portar. Mapa completo e próximos passos em [`docs/FINGERPRINT.md`](FINGERPRINT.md) — nada implementado ainda |
| Botões, brilho e tela | ✅ (físico a validar) | Volume+/Volume− (gpio-keys/PMIC resin), Power (pm8941_pwrkey, wakeup; **acorda da suspensão validado fisicamente 29/12**), Assistente (KEY_LEFTMETA); brilho `aw99703-backlight`; volume via `gsd-media-keys` + PipeWire; **apagar/trancar automático** pelo `devuan-mobile-autosuspend` (60 s) com retorno do painel corrigido (patch 0023/0024); tela preta em boot `bootreason=charger` ainda a investigar (contornar com reboot normal) |
| Vibração e flash LED | ✅ (físico confirmado 28/12) | **Vibração:** `CONFIG_INPUT_PM8XXX_VIBRATOR=y`, nó `pmi632_vib` (pmic@3); registra `/dev/input/event0` `pm8xxx_vib_ffmemless` (FF_RUMBLE); `fftest` (EVIOCSFF/EV_FF, 1,5 s) — **vibrou (confirmado pelo usuário)**. **Flash LED:** DTS `led-controller@d300` no `pmic@3` (patch 0018) + `leds-qcom-flash` aceitando o subtipo 3ch `0x05` do PMI632 (patch 0019); registra `/sys/class/leds/white:flash` (`brightness`/`flash_strobe`); `brightness=255` por 3 s — **LED acendeu (confirmado pelo usuário)**; o PMI632 tem boost próprio no charger (`schgm-flash@a600`/`FLASH_ACTIVE`) que o mainline ainda não programa, então o brilho máximo real pode ser maior com esse driver |
| Painel / tela | ✅ (com ressalva) | Renderização e backlight OK (screenshot do Phosh 720×1640, `dpms` On/Off via `org.gnome.ScreenSaver.SetActive`, `aw99703` 0..2047). **Ressalva:** após um desligamento/religamento em que o ABL sobe com `androidboot.mode=charger`/`bootreason=charger`, a tela ficou física e totalmente preta mesmo com o Phosh renderizando (screenshot OK, `dpms=On`, brilho 2047, reguladores LCDB ligados); um reboot normal fez a tela voltar. Se acontecer de novo, reiniciar o aparelho |
| Câmera / vídeo (Venus) | 🟡 CAMSS/CCI prontos; sensores NÃO iniciados | patches 0020/0021: CAMSS SM6115 + CCI probeiam (`/dev/media0`, `/dev/video*`, `/dev/i2c-0..2`). **Nenhum sensor tem driver ainda** (OV64B, OV16A1Q, OV02B10, OV02B1B; o DT downstream não traz endereços I2C/init sequences — estão nos blobs do vendor). Levantamento completo de pinos/GPIOs/reguladores/CCI e referências de drivers em [`docs/CAMERA.md`](CAMERA.md); falta driver V4L2+DTS, libcamera/Megapixels/soft ISP, Venus e boost do flash. **Não tira foto** |
| Bateria / carga (QGauge + charger SMB5 do PMI632 + Type-C PMI632) | ✅ (OTG host não testado) | `CONFIG_BATTERY_QCOM_QG=y` + `CONFIG_NVMEM_SPMI_SDAM=y` + patch 0005 (status pela corrente) + patch 0006 (SMB5); UPower/Phosh mostram bateria, energia (27,5 Wh), taxa e temperatura; **Type-C**: `CONFIG_REGULATOR_QCOM_USB_VBUS=y` (estava `=m` e o rootfs não tem módulos → o `fw_devlink` prendia `typec@1500` em deferred probe para sempre) — após o kernel novo `deferred=[]`, `/sys/class/typec/port0` + `port0-partner` existem, `power_role=source [sink]`, `data_role=host [device]`, o cabo/charger é detectado (`pm8150b-charger online=1`, `line_power_tcpm_source_psy…` no UPower); `pd-disable` no DTS (sem PD); OTG host (`source`/VBUS) não testado por falta de adaptador |
| Suspensão (`s2idle`) + tela automática | ✅ (físico validado 29/12) | `s2idle` via `loginctl suspend`/elogind + hook do UDC + patch 0015/0016. **Painel corrigido (patches 0023/0024)**: o FT8006S não aceitava re-init depois do DPMS off porque o LCDB NCP (avee) era desligado/religado sem reset; agora `ft8006s_prepare/unprepare` mantêm vddi/avdd/avee ligados, usam os atrasos do vendor (50 ms antes do init; 0x17 sem espera e 0x18 + 150 ms) e pulsam o **reset GPIO 82** (`reset-gpios`, ativo alto). O `iio-sensor-proxy`/Phosh volta; validado fisicamente pelo usuário: blank→wake acende, ciclo completo do `devuan-mobile-autosuspend` (tela apaga 60 s, suspende 180 s bateria/900 s AC, RTC acorda, `suspend_stats success=1`) acende a tela de bloqueio, e o **botão Power acorda** o aparelho. Sessão ganhou espera pelo DRM DSI-1 + 5 tentativas de phoc (corrige “phoc não subiu” em boot lento). `autosuspend` religado (755). Reset de hardware por long press (~12 s) habilitado no PON (patches 0025/0026, `long-press reset enabled: s1=10256 ms s2=2000 ms type=7`) para recuperar de hangs de shutdown/reboot. Evidência: `docs/evidence/phone-status-2026-12-29-panel-pon.txt` |
| Térmico (TSens + throttling) | ✅ (físico a validar) | patch 0022: `#cooling-cells = <2>` nos 8 CPUs e `cooling-maps` (cpufreq cooling) nas zonas `cpu4/cpu5/cpu6/cpu7/cpu45/cpu67/cpu0123`, com `polling-delay-passive=250` e trips passivos 90/95 °C + crítico 110 °C (GPU 85/110 °C); antes só o GPU tinha cooling device e os CPUs não eram freados pelo `step_wise`. No boot: `cooling_device0 cpufreq-cpu0 (max=7)`, `cooling_device1 cpufreq-cpu4 (max=8)`, `devfreq-5900000.gpu`, `ath10k_thermal`; temperaturas ociosas ~45–48 °C (CPU), 39–40 °C (bateria) e 37 °C (PMI632); durante compilação do kernel (8 núcleos, kernel antigo) `cpu45` chegou a ~79 °C — throttling ativo em uso pesado a confirmar |
| Apps móveis (nativos, PWA, Flatpak, Waydroid) | ✅ base pronta | Método em [`docs/APPS.md`](APPS.md): (1) apps nativos adaptativos já instalados (PIM, Maps, Weather, Loupe, Papers, Amberol, Clapper, Firefox ESR mobile, Epiphany, `kgx`); (2) **PWA via Epiphany** com `devuan-mobile-webapp add <id> <url> [nome] [ícone]` e `devuan-mobile-apps-setup`: launcher com nome = app-id (`org.gnome.Epiphany.WebApp_<id>.desktop`, mais cópia no portal DynamicLauncher), perfil isolado + `.app`; apps padrão criados e no grid: **YouTube, WhatsApp Web, Instagram, Gmail, Google Maps** (YouTube/Epiphany em modo aplicativo testado); o app **IA local** também usa Epiphany com launcher oculto de app-id e sem erros `Could not find application for app-id`; (3) **Flatpak** instalado + Flathub remoto de sistema (`flatpak remote-info flathub org.gnome.Weather` OK) e `XDG_DATA_DIRS` exportado na sessão para os ícones aparecerem no Phosh; (4) **Waydroid** não instalado: o kernel tem `PSI`/cgroups/`memfd`, mas o binder desta árvore é só em Rust (`CONFIG_ANDROID_BINDER_IPC_RUST`, `CONFIG_RUST` desligado) — precisaria habilitar Rust/binder ou backport do binder C, além de imagem Android/LXC/GPU; experimental em 4 GB |
| IA local (llama.cpp) | ✅ rodando no aparelho (CPU, teste de geração via API) | `extra/motorola-cebu/usr/local/bin/devuan-mobile-ai` + atalho `devuan-mobile-ai.desktop` ("IA local (llama.cpp)"): `setup` compilou llama.cpp nativo no celular (`GGML_NATIVE=ON`, CMake Release, GCC 14; `/home/devuan/llama.cpp/build/bin/llama-server`), baixou **Qwen2.5-1.5B-Instruct Q4_K_M** (940 MiB em `/home/devuan/models/`; fallback SmolLM2-360M), `start` sobe `llama-server` em `127.0.0.1:8080` e `web` abre a interface no Epiphany sob demanda (não sobe no boot). Teste com Phosh ativo: RSS do servidor **1081 MiB**, 29 tokens gerados em 3,97 s (**7,06 tok/s**), 53 tokens de prompt a 12,8 tok/s (8,2 s no total), resposta correta em português, temp. máx. ~64 °C logo após; `/swapfile` de 2 GiB ativo (prioridade -1). O kernel atual **não tem `CONFIG_ZRAM`** (`# CONFIG_ZRAM is not set`, sem `/lib/modules`), então o `setup` atualizado detecta/ativa `/swapfile` + `/etc/fstab`; zram fica para um kernel futuro (`docs/AI.md`). `web --no-start` abriu o Epiphany em modo aplicativo com perfil isolado; falta só o usuário usar a tela de chat no painel |

## Evidências no repositório

- `docs/evidence/phone-status-2026-12-29-apps-ui-ai-modem.txt` — apps/PWA, interface pt‑BR/ABNT2/fuso SP, IA local (llama.cpp, medição ~7 tok/s), init final do modem e validação (10/10 boots finais + D1 5/5 + rejeições do tqftpserv + estado do boot final com autosuspend ativo).
- `docs/evidence/phone-status-2026-12-29-power-apps.txt` — pós-kernel novo: Type-C/carga, `suspend_stats` (success=1), cooling devices/trips, autosuspend, sensores, Wi‑Fi (5 GHz/hotspot), BT Media1, GeoClue/GPS, apps (webapp/Flatpak), rootfs resize.
- `docs/evidence/phone-status-2026-12-29-panel-pon.txt` — pós-correção do painel (0023/0024) e reset long-press PON (0025/0026): log `long-press reset enabled`, prepare/unprepare, sessão automática, autosuspend, Wi‑Fi/BT/sensores.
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
3. **Suspensão/tela automática — FEITO 29/12**: painel corrigido (patches 0023/0024:
   mantém trilhos, atrasos do vendor e pulsa reset GPIO82), `devuan-mobile-autosuspend`
   religado (idle 60 s, suspensão 180 s bateria / 900 s tomada, pausa com áudio) e
   validado fisicamente (blank/wake, ciclo completo com s2idle+RTC, botão Power
   acordando). Sessão com retry do phoc; reset de hardware por long press habilitado
   no PON (patches 0025/0026; ~12 s). Falta medir autonomia real (horas), testar
   suspensão durante chamadas/rede e confirmar fisicamente o long press do Power.
4. **Câmera** — CAMSS/CCI prontos (0020/0021); **não iniciada**: faltam drivers V4L2
   + DTS dos sensores do cebu (OV64B, OV16A1Q, OV02B10, OV02B1B), tabelas de init dos
   blobs do vendor, libcamera/Megapixels + soft ISP, Venus e boost do flash. Mapa de
   pinos/CCI/reguladores e referências em [`docs/CAMERA.md`](CAMERA.md).
   **FPC1020** — não iniciado: mapa de GPIOs (65/104/34/106), candidato SPI QUP5
   gpio14-17, driver kernel comunitário + subsistema/libfprint a portar; ver
   [`docs/FINGERPRINT.md`](FINGERPRINT.md).
5. **Flash/vibração — confirmados fisicamente em 28/12** (`pm8xxx_vib_ffmemless` vibra;
   `white:flash` acende). Opcional: implementar o boost do PMI632 (`schgm-flash@a600` /
   `FLASH_ACTIVE` no charger) para brilho máximo real do flash/torch.
6. **Testes físicos pendentes**: rotação automática (matriz 180° do acelerômetro); som
   no ouvido/alto-falante/fone/microfone; brilho e volume físicos; GPS em céu aberto
   com `devuan-mobile-gps-test` ou Mapas (30–120 s de fix); parear fone/headset
   Bluetooth (A2DP/HFP/BLE); cabo/OTG host no Type-C; autonomia real e aquecimento em
   uso pesado (throttling novo); confirmar long press Power (~12 s) resetando.
   **Modem/Wi‑Fi**: crash intermitente `User-PD grace timer expired for wlan_process`
   corrigido no init (`sleep 3` + `/var/lib/tqftpserv/datablock`; ver `docs/MODEM.md`
   e evidência nova). Se o desligamento normal travar após um crash antigo, usar
   `sync; echo b > /proc/sysrq-trigger` ou o reset PON (~12 s). Telefonia/dados
   móveis seguem pendentes (sem SIM; falta IPA do SM6115 e patch do ModemManager).
7. **Rootfs limpo final** com o manifesto atual (Epiphany, Flatpak, `locales`,
   `gnome-console`, `dconf-cli`, `iw`, `dnsmasq-base`, … — 975 pacotes no último
   build; overlay novo de UI/PWA/AI/modem incluído) e reinstalação limpa para
   validar 100% reproduzível; o `modemmanager` do rootfs limpo ainda precisa do patch
   `0001-base-modem-allow-qcom-soc-without-net-port.patch`; **apps Android (Waydroid)**
   só depois de habilitar binder (Rust ou backport C) — ver `docs/APPS.md`.
8. Validar/opcional: sessão **Sxmo** ultra-leve e/ou flavor Maemo Leste/Hildon.