# Estado do projeto — 27/12/2026

Resumo honesto do que está pronto, do que foi verificado no aparelho e do que ainda falta.
Aparelho alvo: **Motorola Moto G9 Power XT2091-4** (`cebu`, SM6115/Snapdragon 662, Adreno 610,
4 GB RAM, 128 GB, tela 720×1640 @ 280 dpi, LineageOS 23.0 / Android 16 `userdebug`).

## Matriz de suporte

| Camada | Estado | Observação / evidência |
|---|---|---|
| Fork `ypernicosis/devuan-mobile` de `devuan/arm-sdk` | ✅ | rede de forks preservada; board `boards/motorola-cebu.sh` adicionado |
| Rootfs Devuan 6 Excalibur arm64 | ✅ | `mobile/build.sh` → `devuan-mobile-cebu-rootfs.tar.zst`/`.tar.gz` + `SHA256SUMS` |
| Sem systemd | ✅ | `sysvinit-core` + `eudev` + `elogind` + `seatd`; `build-rootfs.sh` falha se `systemd` for instalado; manifesto em `mobile/packages/rootfs.manifest` |
| Phosh 0.46 (phoc 0.46, phosh-osk-stub, squeekboard, phrog) | ✅ | lock screen capturada no aparelho: `docs/evidence/phone-chroot-phosh-headless.png` (720×1640) |
| Sessão própria sem `gnome-session` | ✅ | `extra/motorola-cebu/usr/local/bin/devuan-mobile-session` + `/etc/init.d/devuan-mobile-phosh` |
| Chroot não destrutivo no aparelho | ✅ | `mobile/scripts/chroot-{install,enter}.sh`, `lib-phone.sh`; rootfs em `/data/local/tmp/devuan` |
| Touchscreen FocalTech `fts_ts` | ✅ (evdev + libinput no chroot) | `docs/evidence/touch-test.log`: `evtest` e `libinput debug-events` decodificam `TOUCH_DOWN/MOTION/UP` com 10 slots, `INPUT_PROP_DIRECT`, 0..720 × 0..1640 |
| Display no chroot (kernel Android 4.19) | ⚠️ bloqueado | `msm_drm` do LineageOS 4.19 não anuncia `DRM_CAP_DUMB_BUFFER`; `SurfaceFlinger` é dono do DRM master; não há `/dev/tty0`/VT. Phoc/Weston diretos falham ("not a KMS device") e `WLR_BACKENDS=headless,libinput` com `LIBSEAT_BACKEND=builtin` falha em `libseat: Could not open terminal for VT 0`. Por isso a UI é testada em `WLR_BACKENDS=headless` + `WLR_RENDERER=pixman` (sem input ao vivo; o toque é validado separadamente com `evtest`/`libinput debug-events`) |
| Renderização por software (pixman) no aparelho | ✅ | screenshot gerado no próprio celular com `grim` |
| Wi-Fi/BT/GPU/áudio/câmera/telefonia | ⏳ | firmware incluído no rootfs (`firmware-qcom-soc`, `firmware-misc-nonfree`), mas depende de kernel mainline + userspace de modem; no chroot Android os drivers são os do Android |
| Kernel mainline do `cebu` | ⚠️ parcial upstream | `valpackett/linux-qclaptops` (`uwu-next`, base `b97bcfe6f`, Linux 7.4.0-rc6) só tem DTS/driver para a variante **Tianma** (painel Novatek NT36525B + touch Novatek SPI) |
| Patches DSBJ: painel FocalTech **FT8006S** | 🧪 compila; não testado em hardware | `kernel/cebu-dsbj/000{1,2,3}-*.patch` (binding, driver DRM com a sequência de 114 comandos da DTSI downstream, DTS `sm6115-motorola-cebu-dsbj.dts`) |
| Patches DSBJ: touch FocalTech **FT8006S_AA SPI** | 🧪 compila; não testado em hardware | `kernel/cebu-dsbj/0004-*.patch` (porta do driver downstream `focaltech_0flash_mmi`: protocolo SPI v1.1, download do firmware `focaltech_ts_fw_dsbj.bin` para PRAM + ECC, reporte MT-B de 10 toques) |
| Kernel/DTB/initramfs/boot.img v2 | ✅ gerados | `mobile/scripts/{build-kernel,build-initramfs,build-bootimg}.sh`, `mkbootimg-v2.py` (validado contra o `boot_b` stock) |
| Imagem rootfs ext4 (`devuan-rootfs`) e initramfs ACM/ECM | ✅ ferramentas prontas | `make-rootfs-image.sh`, `mobile/initramfs/init` (console USB ACM + rede ECM + fbcon + switch_root) |
| Boot completo / flash | ⏳ primeiro teste pendente | ferramentas em `mobile/scripts/switch-os.sh` e roteiro em `docs/SWITCH-OS.md`; armazenamento do rootfs: microSD (não apaga Android) ou `userdata` (apaga dados; `/data` atual é criptografado com dm-default-key) |

## O que foi verificado no aparelho (evidências)

1. **Phosh rodando no Moto G9 Power** — `docs/evidence/phone-chroot-phosh-headless.png`
   (720×1640; tela de bloqueio do Phosh com relógio, data e "Slide up to unlock").
   Gerado pelo script `mobile/scripts/chroot-run-phosh-headless.sh` a partir da sessão
   `devuan-mobile-session` (phoc + phosh + phosh-osk-stub + gsd-*), sem `gnome-session`.
2. **Touchscreen `fts_ts`** — `docs/evidence/touch-test.log`:
   - Android `getevent -lp /dev/input/event2`: `fts_ts`, `INPUT_PROP_DIRECT`, `BTN_TOUCH`,
     `ABS_MT_SLOT` 0..9, `ABS_MT_TOUCH_MAJOR` 0..255, `ABS_MT_POSITION_X` 0..720,
     `ABS_MT_POSITION_Y` 0..1640, `ABS_MT_TRACKING_ID` 0..65535, `ABS_MT_PRESSURE` 0..255.
   - Dentro do chroot Devuan: `evtest /dev/input/event2` recebe os eventos do toque
     injetado via `sendevent` (mesmo caminho do toque físico).
   - Com `udevd`/`eudev` ativo no chroot: `libinput debug-events --device /dev/input/event2`
     reconhece `DEVICE_ADDED fts_ts seat0 ... cap:t ntouches 10` e decodifica
     `TOUCH_DOWN` → `TOUCH_MOTION` → `TOUCH_UP`. É a mesma pilha (`libinput`) usada pelo
     Phoc/Phosh.
   - Observação: no kernel Android 4.19 o libinput mostra `+4294967.295s` no primeiro
     evento por diferença de relógio dos timestamps do evdev; inofensivo no protótipo e
     não ocorre em kernel mainline. O dispositivo não informa resolução física (mm), então
     as coordenadas aparecem como mm aproximados; o mapeamento para a tela é feito pelo
     tamanho lógico 360×820 (escala 2).
3. **Cabeçalho do `boot_b` stock** — `.cache/bootinfo/boot_b-stock.img` (100.663.296 bytes)
   analisado; valores replicados em `boards/motorola-cebu.sh` e `docs/RESEARCH.md`.

## Limitações conhecidas do protótipo chroot

- **Sem display físico nem toque ao vivo na UI:** a UI Phosh só pode ser vista hoje via
  screenshot (`grim`), não na tela do celular, porque o kernel Android não permite KMS/dumb
  buffers nem VT. Pela mesma razão (falta de VT), o backend `libinput` do wlroots não inicia
  no chroot; o toque é comprovado com `evtest` e `libinput debug-events` (mesma biblioteca
  que o Phoc usa). Em kernel mainline com DRM/VT isso deixa de ser limitação.
- **Rede:** dentro do chroot não há DNS do Android; para `apt` no chroot copie
  `/etc/resolv.conf` do host Android (ou use `adb reverse`/proxy) e configure a rota.
  No sistema com boot real (kernel mainline + NetworkManager) isso não se aplica.
- **SELinux:** `setenforce 0` é aplicado só durante os comandos do chroot e restaurado
  para `enforcing` no fim (`lib-phone.sh`). Nada é gravado fora de `/data/local/tmp`.
- **Energia:** o teste headless usa renderização por software (pixman); não é indicado
  para uso prolongado (esquenta e consome bateria).

## Próximos passos (em ordem)

1. **Portar o painel FT8006S (DSBJ)** para o DRM mainline (`panel-focaltech-*` ou
   equivalente) + DTS `sm6115-motorola-cebu-dsbj.dts`, usando o DTS Tianma como modelo.
2. **Portar o touch FocalTech SPI `fts_ts`** (ou verificar driver mainline FocalTech SPI)
   no nó `qup_spi0`.
3. Gerar `boot.img` v2 com DTB correto e initramfs que monte uma imagem ext4 do rootfs em
   `userdata` (ou partição dedicada). Testar com `fastboot boot` se o bootloader permitir;
   só depois gravar `boot_b` — **com backup e consentimento explícito**.
4. Fechar lacunas de hardware (áudio, câmera, modem/telefonia) acompanhando o trabalho
   mainline do SM6115 (veja `docs/RESEARCH.md`).
5. Opcional: demo ao vivo no Android via Termux:X11
   (`WLR_BACKENDS=x11 devuan-mobile-session` aninhado no X server do Termux:X11).
