# Devuan Mobile — perfil `motorola-cebu` (Moto G9 Power)

Fork do **[devuan/arm-sdk](https://github.com/devuan/arm-sdk)** criado para produzir uma
versão **mobile touch screen do Devuan**, sem systemd, voltada ao
**Motorola Moto G9 Power (XT2091-4, codinome `cebu`, Snapdragon 662 / SM6115 "bengal")**.

- Fork: <https://github.com/ypernicosis/devuan-mobile> (rede de forks de `devuan/arm-sdk`)
- Base: **Devuan 6 Excalibur** (`arm64`, `sysvinit-core`, sem `systemd`)
- Interface: **Phosh 0.46** (`phoc`, `phosh`, `phosh-osk-stub`) em modo enxuto + apps essenciais (Calls, Chats, Contatos, Configurações, Terminal (Foot)); apps extras são instalados sob demanda (`docs/APPS.md`)
- Overlay do aparelho: `extra/motorola-cebu/` (sessão, init.d, phoc.ini 720×1640, polkit, fontes, motd)
- Board arm-sdk: `boards/motorola-cebu.sh` (validado em boot real no aparelho — ver `docs/STATUS.md`)
- Toolchain nova e reproduzível: `mobile/` (Docker `linux/arm64` + `debootstrap` + overlay + empacotamento)
- Protótipo histórico **sem flash**: `mobile/scripts/chroot-*.sh` (chroot via `adb`, só funciona com Android/LineageOS ainda instalado)

> **Status (29/12/2026): Linux-only funcionando no aparelho.** O Android foi removido do
> armazenamento interno e o Moto G9 Power inicia **direto pelo ABL da Motorola no kernel
> Linux mainline** (sem U-Boot, sem Android), montando o rootfs **Devuan 6 Excalibur +
> Phosh 0.46** em `userdata`. Funcionam no aparelho: **painel FT8006S (DRM/DSI) +
> backlight AW99703, touch FocalTech FT8006S_AA por SPI (driver mainline com download de
> firmware), GPU Adreno 610 (zap shader + SQE), USB ACM (console) + ECM (rede/SSH), eMMC
> e rootfs interno**. Evidências: [docs/evidence/phone-phosh-live.png](docs/evidence/phone-phosh-live.png)
> e [docs/evidence/phone-abl-boot-dmesg.log](docs/evidence/phone-abl-boot-dmesg.log).
> O caminho de boot validado é o **boot.img v1** (`gzip(Image)+DTB` anexado, `dtbo`
> apagado, vbmeta Linux mínima, slot `b` marcado *successful* no GPT) — detalhes em
> [docs/ABL.md](docs/ABL.md). Também funcionam no aparelho: Wi‑Fi (5 GHz/hotspot), Bluetooth,
> áudio, sensores, Type‑C/carga, suspensão/painel e **interface em português (pt‑BR, ABNT2,
> fuso São Paulo)**. O crash intermitente do modem/Wi‑Fi foi corrigido no init
> (`docs/MODEM.md`). **O rootfs é enxuto**: sem Firefox/Epiphany, PWAs (Google/WhatsApp),
> apps de mídia/PIM, IA/llama.cpp ou apps Flatpak pré-instalados; ficam apenas os apps
> essenciais (Calls, Chats, Contatos, Configurações, Terminal (Foot), Mobile Settings) + `apt`
> + Flatpak/Flathub sem apps, para você instalar o que quiser depois (`docs/APPS.md`).
> GPS/GeoClue ficam instalados mas desligados por padrão. Ainda pendentes:
> telefonia/dados móveis, câmera e impressão digital ([docs/STATUS.md](docs/STATUS.md)).

## O que já funciona (verificado no aparelho)

| Item | Estado | Evidência |
|---|---|---|
| Boot direto pelo ABL no kernel mainline (Linux-only, sem Android/U-Boot) | ✅ | `docs/ABL.md`, `docs/evidence/phone-abl-boot-dmesg.log` |
| Rootfs Devuan Excalibur 6 arm64 sem systemd em `userdata` (4 GiB ext4) | ✅ | `mounted filesystem ... mmcblk0p77`, login/SSH |
| Phosh 0.46 (Phoc + Phosh + OSK + gsd) na tela real, com GPU Adreno 610 | ✅ | `docs/evidence/phone-phosh-live.png` (720×1640, `grim` no aparelho) |
| Painel FocalTech FT8006S + backlight AW99703 + regulador LCDB | ✅ | `kernel/cebu-dsbj/000{1,2,3}`, dmesg `Initialized msm`, `fb0: msmdrmfb`, `aw99703-backlight` |
| Touchscreen FocalTech FT8006S_AA SPI | ✅ toque funcionando na UI | `kernel/cebu-dsbj/0004` (SPI **v1.1.1**), dmesg `FocalTech FT8006S_AA touchscreen ready`, `input: fts_ts` |
| Console USB ACM + rede USB ECM (SSH/transferência) | ✅ | `ttyGS0` (`/dev/cu.usbmodem*`), `usb0` `192.168.7.1/24`, SSH por IPv6 link-local |
| Remoção completa do Android + slot A/B persistente | ✅ | `super`, `metadata`, `misc`, `recovery_*`, `boot_a`, `dtbo_*` descartados; vbmeta Linux mínima; `boot_b` GPT *successful* (`mark-boot-successful.py`) |
| Wi‑Fi/BT (WCN3990/3950), áudio (LPASS/WCD937x/AW88258), sensores (SSC), Type‑C/carga, suspensão (`s2idle`) com painel OK | ✅ | `docs/STATUS.md`, evidências 28–29/12 |
| UI leve em pt‑BR (ABNT2, fuso SP, relógio 24 h, animações off) com 6 apps essenciais no grid; base para instalar apps sob demanda (apt + Flatpak/Flathub sem apps) | ✅ | `docs/UI.md`, `docs/APPS.md`, `docs/evidence/phone-status-2026-12-29-cleanup.txt` |
| GPS/GeoClue | 🟡 instalado, **desligado por padrão** (religar em `docs/APPS.md`) | `docs/STATUS.md`, `docs/APPS.md` |
| Modem/telefonia | 🟡 crash do Wi‑Fi corrigido; sem SIM/dados | `docs/MODEM.md` (init com `sleep 3` + `/var/lib/tqftpserv/datablock`) |
| Câmera (CAMSS/CCI prontos, sem drivers de sensor) e impressão digital FPC1020 | ⏳ | `docs/CAMERA.md`, `docs/FINGERPRINT.md` |

Matriz completa: [docs/STATUS.md](docs/STATUS.md).

## Construir

Requisitos no host: Docker (com suporte a `linux/arm64`; em Mac Apple Silicon é nativo), `bash`, `adb` (só para os scripts de aparelho).

```bash
./mobile/build.sh            # imagem builder + rootfs (.tar.zst e .tar.gz) em build/
# ou:
SKIP_GZ=1 ./mobile/build.sh rootfs   # apenas .tar.zst (mais rápido)
```

O build roda dentro de um volume Docker (`devuan-mobile-build`) porque o `debootstrap`/`dpkg`
não funciona em bind mount do macOS (virtiofs); o repositório é montado somente-leitura em
`/repo` e os artefatos são copiados para `build/` com `docker cp`.

Saídas em `build/`:

- `devuan-mobile-cebu-rootfs.tar.zst` / `.tar.gz` — rootfs completo (Devuan Mobile, perfil cebu)
- `devuan-mobile-cebu-packages.txt` — manifesto exato de pacotes (`dpkg-query`); também copiado
  para `mobile/packages/rootfs.manifest`
- `devuan-mobile-cebu-checks.txt` — conferência de init/systemd/versões-chave
- `SHA256SUMS`

## Rodar no Moto G9 Power sem flash (chroot não destrutivo)

Requer `adb` autorizado e `adb root` funcional (LineageOS 23 `userdebug`). Tudo é instalado em
`/data/local/tmp/devuan`; **nenhuma partição do Android é alterada**. O SELinux fica em
`permissive` apenas durante os comandos do chroot (restaurado para `enforcing` ao final).

```bash
# 1) Envia o rootfs e extrai no aparelho (usa .tar.gz com o tar nativo do Android; .tar.zst via Termux)
./mobile/scripts/chroot-install.sh

# 2) Entra no Devuan Mobile (shell interativo)
./mobile/scripts/chroot-enter.sh
#    ou execute um comando direto:
./mobile/scripts/chroot-enter.sh 'cat /etc/devuan-mobile-release; devuan-mobile-info'

# 3) Teste de fumaça da UI móvel: inicia Phosh headless no aparelho e captura a tela (grim)
./mobile/scripts/chroot-run-phosh-headless.sh
#    -> build/phone-phosh-headless.png (720x1640)

# 3b) Teste do touchscreen fts_ts (getevent + evtest no chroot + libinput debug-events)
./mobile/scripts/phone-touch-test.sh
#    -> docs/evidence/touch-test.log (toque sintético via sendevent em /dev/input/event2)

# 4) Remover o protótipo do aparelho (opcional; desmonta e apaga só /data/local/tmp)
./mobile/scripts/chroot-remove.sh
```

## Trocar o Android pelo Devuan Mobile (Linux-only, caminho validado)

Roteiro detalhado em [docs/ABL.md](docs/ABL.md), [docs/INSTALL.md](docs/INSTALL.md) e
[docs/SWITCH-OS.md](docs/SWITCH-OS.md). Resumo das ferramentas:

```bash
./mobile/scripts/build-kernel.sh              # kernel mainline + patches DSBJ (Docker arm64)
./mobile/scripts/extract-vendor-firmware.sh   # firmware do touch; a610_zap.mbn via pil-squasher do modem_b
./mobile/scripts/build-initramfs.sh           # initramfs (inclui firmware do touch; ACM+ECM)
./mobile/scripts/build-bootimg.sh             # boot.img v1 Linux-only (gzip(Image)+DTB anexado)
./mobile/scripts/make-rootfs-image.sh --sparse # rootfs ext4 4 GiB (rótulo devuan-rootfs)
./mobile/scripts/make-linux-vbmeta.sh         # vbmeta mínima Linux (64 KiB)

# no fastboot do ABL (grava boot_b v1, zera dtbo_a/b, ativa slot b):
./mobile/scripts/wipe-android.sh --yes-wipe-android

# já no Linux (root, pelo console USB ou SSH): transferir/gravar rootfs em userdata e então:
./mobile/scripts/ondevice-wipe-android.sh --vbmeta-linux build/vbmeta-linux-64k.img
python3 ./mobile/scripts/mark-boot-successful.py
```

> **Não use boot.img v2 com DTB na seção dtb neste aparelho com dtbo apagado**: o ABL da
> Motorola não inicia (nem a imagem stock v2 sobe sem dtbo válido). O formato v1 com
> `Image.gz + DTB` anexado é o que funciona direto pelo ABL — veja `docs/ABL.md`.
>
> **Não deixe `vbmeta_b` zerada** (o ABL retorna `INVALID_METADATA` e recusa o boot);
> use a vbmeta Linux mínima. E rode `mark-boot-successful.py`: sem isso o slot `b` esgota
> as 7 tentativas e o celular para de bootar (tela vermelha “No valid operating system”).

## Estrutura do repositório

```
boards/motorola-cebu.sh        # board arm-sdk (kernel mainline + boot.img v1 Linux-only cebu)
boards/kernel-configs/cebu.fragment  # fragmento de config do kernel SM6115/DSBJ
extra/motorola-cebu/           # overlay do rootfs (sessão, init.d, phoc.ini, polkit, motd…)
kernel/cebu-dsbj/              # patches mainline: painel FT8006S, DTS DSBJ, touch FTS SPI
mobile/
  initramfs/init               # initramfs de bring-up: USB ACM/ECM, fbcon, busca do rootfs
  scripts/build-kernel.sh      # compila kernel + DTB no Docker (volume devuan-mobile-kernel)
  scripts/build-initramfs.sh   # monta o initramfs busybox
  scripts/build-bootimg.sh     # empacota boot.img v1 Linux-only (gzip(Image)+DTB, mkbootimg-v2.py)
  scripts/make-rootfs-image.sh # imagem ext4 do rootfs (microSD ou userdata)
  scripts/switch-os.sh         # backup/test-boot/flash-kernel/flash-rootfs-internal/rollback
  scripts/extract-vendor-firmware.sh  # extrai firmware do touch do /vendor/firmware via adb
  build.sh                     # build reproduzível via Docker arm64
  docker/builder.Dockerfile    # ambiente de build (debootstrap + keyring oficial Devuan)
  docker/devuan-archive-keyring.gpg
  packages/mobile.list         # Phosh 0.46 enxuto + apps essenciais + ferramentas (sem apps de terceiros/IA)
  packages/cebu.list           # firmware qcom/misc + rede + Flatpak base (sem apps) para SM6115
  packages/rootfs.manifest     # manifesto de versões exatas (gerado no build)
  scripts/build-rootfs.sh      # debootstrap + apt + overlay + empacotamento
  scripts/lib-phone.sh         # funções adb/chroot
  scripts/chroot-install.sh    # instala o rootfs em /data/local/tmp/devuan
  scripts/chroot-enter.sh      # shell/comando no chroot do aparelho
  scripts/chroot-run-phosh-headless.sh  # inicia Phosh e captura screenshot no aparelho
  scripts/chroot-remove.sh     # remove o protótipo de /data/local/tmp
  scripts/phone-touch-test.sh  # valida o touchscreen fts_ts com evdev/libinput
  scripts/bootimg-info.py      # lê cabeçalho de boot.img Android (v0..v2)
docs/
  STATUS.md                    # matriz de suporte e limitações
  INSTALL.md                   # instalação, teste e (futuro) flash/rollback
  RESEARCH.md                  # fontes upstream (Val Packett/LKML, Nura, LineageOS, Movuan…)
  CREDITS.md                   # linhagem, autores e referências
  evidence/                    # screenshot e logs coletados no aparelho (Phosh + touch fts_ts)
sdk, config, lib/, boards/, extra/  # base upstream do devuan/arm-sdk (GPL-3.0)
README.arm-sdk.md              # README original do arm-sdk
```

## Credenciais padrão do rootfs

- `root` / `toor`
- `devuan` / `1234` (grupos: `sudo`, `video`, `render`, `input`, `audio`, `netdev`, `plugdev`, `bluetooth`, `dialout`; `sudo` pede `1234`)

Troque com `passwd` antes de qualquer uso em rede.

## Linhagem e créditos

Este repositório é um fork de [`devuan/arm-sdk`](https://github.com/devuan/arm-sdk)
(Ivan J. / parazyd, GPL-3.0). O rootfs usa os repositórios oficiais do
[Devuan Excalibur 6.0](https://www.devuan.org). A UI móvel usa
[Phosh](https://phosh.mobi/) / Phoc / Squeekboard / phosh-osk-stub / Phrog.
Aportes mainline do Moto G9 Power: Val Packett (`valpackett/linux-qclaptops`, série LKML
`[PATCH 0/6] arm64: dts: qcom: Add Moto G9 Play (guamp) / Power (cebu)`). Mais referências em
[docs/RESEARCH.md](docs/RESEARCH.md) e a lista completa de créditos em
[docs/CREDITS.md](docs/CREDITS.md).

## Licença

GPL-3.0, herdada do `devuan/arm-sdk` (veja `LICENSE`).
