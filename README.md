# Devuan Mobile — perfil `motorola-cebu` (Moto G9 Power)

Fork do **[devuan/arm-sdk](https://github.com/devuan/arm-sdk)** criado para produzir uma
versão **mobile touch screen do Devuan**, sem systemd, voltada ao
**Motorola Moto G9 Power (XT2091-4, codinome `cebu`, Snapdragon 662 / SM6115 "bengal")**.

- Fork: <https://github.com/ypernicosis/devuan-mobile> (rede de forks de `devuan/arm-sdk`)
- Base: **Devuan 6 Excalibur** (`arm64`, `sysvinit-core`, sem `systemd`)
- Interface: **Phosh 0.46** (`phoc`, `phosh`, `phosh-osk-stub`, `squeekboard`, `phrog`) + apps GNOME adaptativos
- Overlay do aparelho: `extra/motorola-cebu/` (sessão, init.d, phoc.ini 720×1640, polkit, fontes, motd)
- Board arm-sdk: `boards/motorola-cebu.sh` (experimental; compilação de kernel/boot ainda não testada em boot real)
- Toolchain nova e reproduzível: `mobile/` (Docker `linux/arm64` + `debootstrap` + overlay + empacotamento)
- Teste no aparelho **sem flash e sem apagar dados**: `mobile/scripts/chroot-*.sh` (chroot via `adb`)

> **Status honesto (27/12/2026):** o *userspace* mobile (rootfs Devuan Excalibur + Phosh)
> está construído e **rodando dentro do Moto G9 Power** via chroot não destrutivo — veja
> [docs/evidence/phone-chroot-phosh-headless.png](docs/evidence/phone-chroot-phosh-headless.png).
> Para a troca de OS, o fork agora traz uma **série de patches mainline** para a variante
> **DSBJ FocalTech FT8006S** (driver de painel DRM, DTS e driver SPI de touch com download
> de firmware) em [`kernel/cebu-dsbj/`](kernel/cebu-dsbj/README.md), além do initramfs de
> bring-up (console USB ACM/ECM + fbcon) e das ferramentas de boot/gravação
> (`docs/SWITCH-OS.md`). Os drivers novos **compilam** (kernel 7.4.0-rc6 + DTB gerados),
> mas o **primeiro boot em hardware ainda não foi validado**. Escolha do armazenamento do
> rootfs: microSD (não apaga o Android) ou `userdata` interno (apaga os dados do Android)
> — veja [docs/SWITCH-OS.md](docs/SWITCH-OS.md).

## O que já funciona (verificado)

| Item | Estado | Evidência |
|---|---|---|
| Rootfs Devuan Excalibur 6 arm64 sem systemd | ✅ construído por script | `mobile/build.sh`, `build/SHA256SUMS`, `mobile/packages/rootfs.manifest` |
| Phosh 0.46 (Phoc + Phosh + OSK + gsd) | ✅ roda no aparelho (chroot, headless/pixman) | `docs/evidence/phone-chroot-phosh-headless.png` (720×1640) |
| Sessão própria sem `gnome-session`/systemd | ✅ `devuan-mobile-session` + `init.d/devuan-mobile-phosh` | `extra/motorola-cebu/usr/local/bin/devuan-mobile-session` |
| Touchscreen `fts_ts` reconhecido | ✅ (ver relatório de testes) | `docs/evidence/touch-test.log` |
| DRM/DSI no kernel Android 4.19 | ⚠️ limitação | `msm_drm` não suporta *dumb buffers* → Phoc/Weston diretos falham; SurfaceFlinger detém o DRM master |
| Kernel mainline DSBJ (painel FT8006S + touch `fts_ts`) | 🧪 compila; não testado em hardware | `kernel/cebu-dsbj/*.patch`, `build/kernel/Image.gz`, `sm6115-motorola-cebu-dsbj.dtb` |
| Troca de OS (boot.img v2, initramfs ACM/ECM, imagem ext4, fastboot) | 🧰 ferramentas prontas | `mobile/scripts/{build-kernel,build-initramfs,build-bootimg,make-rootfs-image,switch-os}.sh`, `docs/SWITCH-OS.md` |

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

## Trocar o Android pelo Devuan Mobile

Ferramentas e roteiro completo em [docs/SWITCH-OS.md](docs/SWITCH-OS.md):

```bash
./mobile/scripts/extract-vendor-firmware.sh   # firmware do touch extraído do próprio aparelho
./mobile/scripts/build-kernel.sh              # kernel mainline + patches DSBJ (Docker arm64)
./mobile/scripts/build-bootimg.sh             # boot.img v2 (kernel + DTB + initramfs ACM/ECM)
./mobile/scripts/make-rootfs-image.sh         # imagem ext4 4 GiB (rótulo devuan-rootfs)
./mobile/scripts/switch-os.sh backup          # backup de boot_a/boot_b em build/backup/
./mobile/scripts/switch-os.sh test-boot       # fastboot boot (não grava nada)
./mobile/scripts/switch-os.sh flash-kernel    # grava boot_b (rollback: switch-os.sh rollback)
```

O rootfs pode ficar em um **microSD** (não apaga o Android) ou no **`userdata` interno**
(apaga os dados do Android; exige `--erase-userdata`). O `/data` atual do Android usa
criptografia de metadados (dm-default-key) e não é legível pelo kernel mainline.

## Estrutura do repositório

```
boards/motorola-cebu.sh        # board arm-sdk (kernel mainline + boot.img v2 cebu)
boards/kernel-configs/cebu.fragment  # fragmento de config do kernel SM6115/DSBJ
extra/motorola-cebu/           # overlay do rootfs (sessão, init.d, phoc.ini, polkit, motd…)
kernel/cebu-dsbj/              # patches mainline: painel FT8006S, DTS DSBJ, touch FTS SPI
mobile/
  initramfs/init               # initramfs de bring-up: USB ACM/ECM, fbcon, busca do rootfs
  scripts/build-kernel.sh      # compila kernel + DTB no Docker (volume devuan-mobile-kernel)
  scripts/build-initramfs.sh   # monta o initramfs busybox
  scripts/build-bootimg.sh     # empacota boot.img v2 (mkbootimg-v2.py)
  scripts/make-rootfs-image.sh # imagem ext4 do rootfs (microSD ou userdata)
  scripts/switch-os.sh         # backup/test-boot/flash-kernel/flash-rootfs-internal/rollback
  scripts/extract-vendor-firmware.sh  # extrai firmware do touch do /vendor/firmware via adb
  build.sh                     # build reproduzível via Docker arm64
  docker/builder.Dockerfile    # ambiente de build (debootstrap + keyring oficial Devuan)
  docker/devuan-archive-keyring.gpg
  packages/mobile.list         # Phosh 0.46 + apps touch + ferramentas
  packages/cebu.list           # firmware qcom/misc para SM6115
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
- `devuan` / `devuan` (grupos: `sudo`, `video`, `render`, `input`, `audio`, `netdev`, `plugdev`, `bluetooth`, `dialout`)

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
