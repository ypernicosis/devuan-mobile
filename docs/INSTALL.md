# Instalação e testes

## Modo A — Protótipo não destrutivo (chroot via adb) ✅ recomendado hoje

Neste modo o Devuan Mobile roda **dentro do Android**, em um chroot em
`/data/local/tmp/devuan`. Nenhuma partição do Android é regravada; o Android continua
sendo o dono do display/DRM. Para remover, basta apagar a pasta.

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

O build roda em um volume Docker (`devuan-mobile-build`) — necessário porque `debootstrap`/`dpkg`
não funcionam em bind mount do macOS — e copia os artefatos para `build/` com `docker cp`.
O repositório é montado somente-leitura em `/repo` dentro do container.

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
- `phosh 0.46`, `phoc 0.46`, `phosh-osk-stub 0.46`, `squeekboard 1.43`, `phrog 0.46`;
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
| `devuan` | `devuan` | `sudo, video, render, input, audio, netdev, plugdev, bluetooth, dialout, cdrom, floppy` |

Troque com `passwd` antes de expor o sistema em rede.

---

## Modo B — Boot completo / flash ⏳ ainda não habilitado

**Não grave nada no aparelho ainda.** O boot completo exige um kernel mainline com driver
para o painel desta unidade (**DSBJ FocalTech FT8006S**, cmdline
`qcom,mdss_dsi_ft8006s_dsbj_video`) e para o touch **FocalTech `fts_ts` via SPI**. A árvore
mainline atual (`valpackett/linux-qclaptops`, branch `uwu-next`) só tem DTS/driver para a
variante **Tianma** (painel Novatek NT36525B + touch `novatek-nvt-ts`). Gravar o
`boot.img` experimental gerado por `boards/motorola-cebu.sh` numa unidade FT8006S
provavelmente resulta em tela preta e touch inoperante.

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
