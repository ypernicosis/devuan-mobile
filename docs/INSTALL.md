# Instalação e testes

## Modo B — Linux-only no armazenamento interno (estado atual, validado em 28/12/2026)

O aparelho está rodando **Devuan + Phosh direto do eMMC**, sem Android, com boot feito
pelo ABL da Motorola no kernel mainline. O roteiro que foi executado neste aparelho:

1. **Builds no host** (Docker arm64; ver `mobile/build.sh` para o rootfs):
   ```bash
   ./mobile/scripts/build-kernel.sh            # kernel 7.4.0-rc6 + patches DSBJ + LCDB=y
   ./mobile/scripts/build-initramfs.sh         # initramfs busybox com firmware do touch
   ./mobile/scripts/build-bootimg.sh           # boot.img v1: gzip(Image)+DTB anexado
   ./mobile/scripts/make-rootfs-image.sh --sparse --size 4G \
       --rootfs "$PWD/build/devuan-mobile-cebu-rootfs.tar.zst" \
       --out "$PWD/build/devuan-mobile-cebu-rootfs.sparse.img"
   ./mobile/scripts/make-linux-vbmeta.sh        # build/vbmeta-linux-64k.img
   ```
   Firmware proprietário necessário (não versionado):
   `build/firmware/vendor/qcom/sm6115/Motorola/cebu/focaltech_ts_fw_dsbj.bin` (touch) e
   `build/firmware/vendor/qcom/sm6115/Motorola/cebu/a610_zap.mbn` (GPU; squash de
   `a610_zap.mdt` + `a610_zap.b00..b02` de `modem_b/image` com `pil-squasher`).
   `build-initramfs.sh` e `make-rootfs-image.sh` copiam `build/firmware/vendor` para
   `/lib/firmware`; o firmware do touch precisa estar no **initramfs** porque o driver
   embutido faz probe antes do `switch_root`.
2. **Fastboot do ABL** (Power + Volume Baixo): `./mobile/scripts/wipe-android.sh
   --yes-wipe-android` grava `boot_b` (v1), zera `dtbo_a/b` e ativa o slot B.
3. **Boot no initramfs** (sem rootfs ainda): o aparelho cria o gadget USB ACM+ECM
   (`/dev/cu.usbmodem*` e interface de rede `cebu bring-up` no macOS, que ganha IP
   `169.254.x.x/16`). No console USB, adicionar um IP 169.254 no `usb0` e transferir o
   rootfs expandido por TCP+gzip:
   ```sh
   ip addr add 169.254.97.80/16 dev usb0
   (nc -l -p 9000 | gzip -dc | dd of=/dev/mmcblk0p77 bs=1M)
   ```
   No host (Python `mobile/scripts/stream_sparse.py` expande a imagem sparse para raw
   e `mobile/scripts/send_tcp.py` envia):
   ```bash
   python3 mobile/scripts/stream_sparse.py devuan-mobile-cebu-rootfs.sparse.img | \
       gzip -1 | python3 mobile/scripts/send_tcp.py 169.254.97.80 9000
   ```
   Se o rootfs for gerado no próprio celular (seção abaixo), a imagem pode ser um
   `gzip` de uma imagem ext4 raw (`mkfs.ext4 -d`), sem precisar de `stream_sparse.py`:
   `gzip -dc rootfs.img.gz | python3 mobile/scripts/send_tcp.py ...`.
   (A imagem sparse tem 4 GiB de sistema de arquivos; o rootfs fica nos primeiros 4 GiB
   de `userdata`.)
4. **Reiniciar** (o initramfs acha `LABEL=devuan-rootfs` e faz `switch_root`). Já no
   Devuan, via console USB ou SSH (`devuan`/`1234`):
   ```bash
   sudo ./ondevice-wipe-android.sh --vbmeta-linux vbmeta-linux-64k.img
   sudo python3 mark-boot-successful.py
   sudo reboot
   ```
   Isso descarta `boot_a`, `dtbo_*`, `recovery_*`, `metadata`, `misc`, `super` e a cauda
   da `userdata`, grava a vbmeta Linux mínima e marca `boot_b` como *successful* no GPT
   (sem isso o slot esgota as 7 tentativas e o aparelho para de bootar).
5. Acesso: SSH pelo link-local IPv6 do `usb0` (`fe80::...%en8`) com usuário `devuan`
   (senha `1234`; root `toor`) ou console serial em `/dev/cu.usbmodem*`.

Detalhes do porquê de cada decisão (v1 vs v2, dtbo, vbmeta, GPT A/B): `docs/ABL.md`.
Estado atual e pendências: `docs/STATUS.md`.

## Modo A — Protótipo histórico não destrutivo (chroot via adb; requer Android)

Neste modo o Devuan Mobile rodava **dentro do Android**, em um chroot em
`/data/local/tmp/devuan`. Nenhuma partição do Android era regravada; o Android continuava
sendo o dono do display/DRM. Serve apenas como referência histórica — o Android não está
mais instalado no aparelho.

### Requisitos

- Moto G9 Power (`cebu`, XT2091-4) com depuração USB ativada e autorizada no computador.
- Build `userdebug` (LineageOS 23 nightly) para `adb root`; SELinux vai para `permissive`
  apenas durante os comandos do chroot e volta para `enforcing` ao final.
- Host com `bash`, `adb` e Docker (para construir o rootfs; ou use um tarball já gerado).
- ~3,5 GB livres no aparelho e bateria com carga suficiente (o teste é leve; o Android
  executa normalmente em paralelo).

### 1. Construir o rootfs (no host)

```bash
./mobile/build.sh
# gera build/devuan-mobile-cebu-rootfs.tar.zst, .tar.gz, SHA256SUMS, manifesto de pacotes
# e build/devuan-mobile-cebu-checks.txt (init/systemd/versões-chave)
```

O build via Docker roda em um volume (`devuan-mobile-build`) — necessário porque
`debootstrap`/`dpkg` não funcionam em bind mount do macOS — e copia os artefatos para
`build/` com `docker cp`. O repositório é montado somente-leitura em `/repo` dentro do
container.

**Alternativa sem Docker/Colima (build 100% no próprio celular):** o celular já é Devuan
arm64. O rootfs agora expande sozinho no boot (`/etc/init.d/devuan-mobile-resize`); se
precisar fazer à mão: `apt install e2fsprogs && sudo resize2fs /dev/mmcblk0p77`.
Instale as ferramentas (`debootstrap gcc make flex bison libssl-dev libelf-dev bc dwarves
cpio kmod rsync device-tree-compiler zstd pigz python3 git`) e copie o repositório
(sem `build/`) para `/home/devuan/devuan-mobile`. Depois:
```bash
cd /home/devuan/devuan-mobile
sudo env ROOT=/home/devuan/devuan-mobile BUILD=/home/devuan/rootfs-build \
    KEYRING=/home/devuan/devuan-mobile/mobile/docker/devuan-archive-keyring.gpg \
    ./mobile/scripts/build-rootfs.sh
```
Para gerar a imagem ext4 no celular: extraia o `.tar.zst` para `/home/devuan/rootfs-img`,
copie `build/firmware/vendor` (do Mac) para `rootfs-img/lib/firmware`, acrescente ao
`etc/inittab` a linha `TGS0:2345:respawn:/sbin/getty -L ttyGS0 115200 vt100`, rode
`mkfs.ext4 -q -F -L devuan-rootfs -m 0 -d /home/devuan/rootfs-img /home/devuan/rootfs.img 4G`
e comprima com `gzip -1`. O kernel (`kernel/cebu-dsbj/*.patch` + `boards/kernel-configs/cebu.fragment`)
também compila nativamente no celular com `make -j4 Image.gz qcom/sm6115-motorola-cebu-dsbj.dtb`.

### 2. Instalar no aparelho

```bash
./mobile/scripts/chroot-install.sh
```

O script:
1. envia o `.tar.gz` para `/data/local/tmp/` (ou reaproveita se já estiver lá);
2. extrai em `/data/local/tmp/devuan` usando o `tar` nativo do Android (toybox, `-xzf`);
   `.tar.zst` é suportado apenas se o GNU tar do Termux estiver instalado;
3. monta `/proc`, `/sys`, `/dev`, `/dev/pts`, `/run` e `/tmp` dentro do rootfs e executa
   um teste rápido (`devuan-mobile-info`).

### 3. Usar

```bash
./mobile/scripts/chroot-enter.sh
# ou um comando único:
./mobile/scripts/chroot-enter.sh 'devuan-mobile-info; ip addr 2>/dev/null | head'
```

Dentro do chroot:

- rootfs: `Devuan GNU/Linux 6 (excalibur)`, init `sysvinit-core`, **sem systemd**;
- `phosh 0.46`, `phoc 0.46`, `phosh-osk-stub 0.46`, `phrog 0.46` (dependência do `phosh-core`; `squeekboard` não é mais instalado);
- rede: a rede do Android não é automaticamente herdada no chroot (o `resolv.conf` do
  rootfs não aponta para o DNS do `netd`); Wi-Fi/Bluetooth exigem o kernel/firmware
  mainline, então não funcionam neste modo.

### 4. Teste da interface móvel (headless + screenshot)

```bash
./mobile/scripts/chroot-run-phosh-headless.sh
# inicia phoc + phosh com WLR_BACKENDS=headless e WLR_RENDERER=pixman,
# espera "Phosh ready", captura com grim (720x1640) e salva build/phone-phosh-headless.png
```

Resultado esperado: a tela de bloqueio do Phosh com relógio, data e "Slide up to unlock"
(veja `docs/evidence/phone-chroot-phosh-headless.png`).

### 5. Teste do touchscreen

```bash
./mobile/scripts/phone-touch-test.sh
# salva docs/evidence/touch-test.log com as capacidades do fts_ts (Android/getevent),
# a visão do evdev dentro do chroot e eventos libinput (quando o udevd interno sobe)
```

O teste injeta um toque sintético via `sendevent` no `/dev/input/event2` (o mesmo caminho
do toque físico). Para validar o vidro físico, rode
`./mobile/scripts/chroot-enter.sh 'evtest /dev/input/event2'` e toque na tela.

### 6. Remover

```bash
./mobile/scripts/chroot-remove.sh
# desmonta proc/sys/dev/run/tmp e apaga /data/local/tmp/devuan e os tarballs do Devuan.
# O backup boot_b-stock.img (se existir) é preservado.
```

### Credenciais padrão do rootfs

| Usuário | Senha | Grupos |
|---|---|---|
| `root` | `toor` | — |
| `devuan` | `1234` | `sudo, video, render, input, audio, netdev, plugdev, bluetooth, dialout, cdrom, floppy` |

Troque com `passwd` antes de expor o sistema em rede.

---

## Modo B — Boot completo / troca de OS 🧪 ferramentas prontas (ver `docs/SWITCH-OS.md`)

O roteiro completo, com todas as ferramentas (`build-kernel.sh`, `build-bootimg.sh`,
`make-rootfs-image.sh`, `switch-os.sh`, `extract-vendor-firmware.sh`) e a decisão sobre
onde guardar o rootfs (microSD × `userdata`), está em **[SWITCH-OS.md](SWITCH-OS.md)**.

Resumo do que foi adicionado para viabilizar o boot mainline nesta unidade:

- `kernel/cebu-dsbj/0001..0003`: driver DRM do painel **DSBJ FocalTech FT8006S**
  (sequência de init extraída da DTSI downstream `dsi-panel-moto-ft8006s-dsbj-hdplus-video.dtsi`)
  + DTS `sm6115-motorola-cebu-dsbj.dts`.
- `kernel/cebu-dsbj/0004`: driver SPI do touch **FocalTech FT8006S_AA** (porta do
  `focaltech_0flash_mmi`; baixa `focaltech_ts_fw_dsbj.bin` para a PRAM via SPI, confere ECC
  e reporta 10 toques MT-B). O firmware é proprietário e deve ser extraído do aparelho com
  `mobile/scripts/extract-vendor-firmware.sh`.
- `mobile/initramfs/init`: console USB ACM (`ttyGS0`) + rede ECM (`usb0`), `fbcon` em
  `console=tty0` e `switch_root` para o rootfs com rótulo `devuan-rootfs`.
- **Estado:** os drivers e o DTB compilam; o primeiro boot em hardware ainda não foi
  validado. O backup do `boot_b` stock está em `build/backup/boot_b-stock.img`
  (sha256 `e3babc49…6bf4b`) e o `switch-os.sh rollback` restaura o Android.

### Pré-requisitos quando o kernel estiver pronto

1. **Backup das partições de boot do slot ativo** (slot `_b` nesta unidade):

   ```bash
   adb shell 'dd if=/dev/block/by-name/boot_b of=/data/local/tmp/boot_b-stock.img'
   adb pull /data/local/tmp/boot_b-stock.img
   # confira o SHA-256 e guarde também uma cópia fora do computador
   ```

2. Bateria ≥ 50% e cabo USB confiável; não interromper o `fastboot flash`.
3. Consentimento explícito do dono do aparelho (o aparelho tem dados, Magisk, Termux,
   apps bancários etc. — o flash de `boot_b` em si não apaga `userdata`, mas um erro de
   imagem pode deixar o sistema sem boot até restaurar o backup via fastboot).
4. Preferir testar primeiro com `fastboot boot boot.img` **se** o bootloader da Motorola
   aceitar boot temporário (a verificar); caso contrário, gravar apenas `boot_b` e manter
   o `boot_a` intacto como segunda via de recuperação.

### Rollback

```bash
fastboot flash boot_b boot_b-stock.img
# ou trocar de slot de volta: fastboot --set-active=a
fastboot reboot
```

### Rascunho do fluxo futuro (rootfs em `userdata`)

- Criar imagem ext4 do rootfs (ex.: `/data/devuan/rootfs.ext4`, 4–8 GB) a partir do
  tarball `devuan-mobile-cebu-rootfs.tar.gz`.
- Initramfs mínimo no `boot.img` (header v2, ver `boards/motorola-cebu.sh`) monta
  `userdata` (f2fs), faz `losetup` da imagem ext4 e `switch_root`.
- Serviços: `eudev`, `dbus`, `elogind`, `seatd`, `NetworkManager`, `devuan-mobile-phosh`
  (Phoc/Phosh via `seatd` + DRM).
