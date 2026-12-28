# Trocar o Android pelo Devuan Mobile (Moto G9 Power, cebu)

> **Atualização 28/12/2026 — leia primeiro `docs/ABL.md` e `docs/INSTALL.md`.**
> O caminho validado no aparelho é o **boot.img v1** (`gzip(Image mainline)+DTB`
> anexado, header_version 1, base `0x10000000`, os_version `0.0.0`), com `dtbo_a/b`
> apagados, vbmeta Linux mínima e `boot_b` marcado *successful* no GPT. O boot.img **v2**
> descrito em partes antigas deste documento **não sobe** neste ABL com dtbo apagado.
> O procedimento real de instalação (transferência do rootfs pelo console USB/rede ECM
> no initramfs, limpeza com `ondevice-wipe-android.sh`, `mark-boot-successful.py`) está
> em `docs/INSTALL.md`/`docs/ABL.md`; as ferramentas `switch-os.sh` continuam úteis para
> backups e inspeção, mas `test-boot`/`flash-rootfs-internal` refletem o modelo antigo
> (v2/fastboot) e não devem ser usados como roteiro principal.

Guia das ferramentas de troca de sistema criadas neste fork. **Leia a seção
"Onde fica o rootfs" antes de gravar qualquer coisa.**

## Visão geral (modelo validado em 28/12/2026)

O boot do Devuan Mobile no aparelho usa:

1. **`boot_b`** (partição de boot do slot ativo `_b`, 96 MiB): payload
   `gzip(Image mainline) + DTB sm6115-motorola-cebu-dsbj.dtb` anexado e initramfs de
   bring-up, empacotados com cabeçalho **v1** (`mobile/scripts/build-bootimg.sh`).
2. **Rootfs Devuan** (ext4, rótulo `devuan-rootfs`): imagem de 4 GiB criada a
   partir do rootfs do projeto, contendo Devuan Excalibur + Phosh 0.46 + firmware etc.,
   gravada nos primeiros 4 GiB de `userdata`. O `/init` do initramfs procura
   `LABEL=devuan-rootfs`, monta em `/newroot` e faz `switch_root /newroot /sbin/init`.
3. **Initramfs** (embutido no boot.img): monta proc/sys/dev, cria um gadget USB
   composto **ACM** (console serial em `/dev/ttyGS0`, aparece no Mac como
   `/dev/cu.usbmodem*`) + **ECM** (rede USB `usb0` em `192.168.7.1/24`), inclui o
   firmware do touch e faz `switch_root` se houver rootfs; senão cai em shell de
   diagnóstico.
4. **GPT do slot B**: atributos de `boot_b` com `successful=1` (senão o ABL esgota as
   7 tentativas e para de bootar). `dtbo_a/b`, `boot_a`, `recovery_*`, `metadata`,
   `misc`, `super` são descartados; `vbmeta_*` recebem uma vbmeta Linux mínima válida.

Os backups em `build/backup/` (`boot_b-stock.img`, `dtbo_*`, `vbmeta_*` em
`build/backup/parts/`) permitem restaurar o Android antigo via fastboot, se necessário
(com `dtbo_b` stock + `boot_b` stock). O backup do `boot_b` original está preservado.

## Ferramentas criadas

| Ferramenta | Função |
|---|---|
| `mobile/scripts/build-kernel.sh` | clona/atualiza `valpackett/linux-qclaptops` (`uwu-next`, commit base `b97bcfe6f`), aplica `kernel/cebu-dsbj/*.patch`, mescla `boards/kernel-configs/cebu.fragment` e compila `Image.gz` + DTB |
| `mobile/scripts/build-initramfs.sh` | monta o initramfs busybox (console USB ACM/ECM + busca de rootfs + shell de diagnóstico) |
| `mobile/scripts/build-bootimg.sh` | empacota `build/devuan-mobile-cebu-boot.img` (cabeçalho v2, `mkbootimg-v2.py`) |
| `mobile/scripts/mkbootimg-v2.py` | empacotador de boot.img v2 em Python (validado contra o `boot_b` stock) |
| `mobile/scripts/bootimg-info.py` | inspeciona cabeçalhos de boot.img Android (v0..v2) |
| `mobile/scripts/extract-vendor-firmware.sh` | extrai do aparelho (`/vendor/firmware`) o firmware proprietário do touch (`focaltech_ts_fw_dsbj.bin`) e o `a610_zap.mbn` |
| `mobile/scripts/make-rootfs-image.sh` | cria a imagem ext4 `devuan-rootfs` (4 GiB) a partir do rootfs, com getty em `ttyGS0` |
| `mobile/scripts/switch-os.sh` | `status`, `backup`, `test-boot` (fastboot boot, não grava), `flash-kernel`, `flash-rootfs-internal --erase-userdata`, `rollback` |

## Onde fica o rootfs — decisão necessária

O `userdata` do Android neste aparelho está **criptografado com criptografia de
metadados** (`ro.crypto.metadata.enabled=true`; `/data` é um dm-default-key
sobre f2fs, chave selada pelo TEE). O kernel mainline **não consegue ler** esse
sistema de arquivos. Portanto há duas opções:

### Opção A — microSD (não apaga o Android) ✅ recomendada

- Requer um cartão microSD (≥ 8 GB; 4 GB é o mínimo) inserido no Moto G9 Power.
- O Android continua intacto no armazenamento interno; só o `boot_b` é trocado
  (e restaurado por `switch-os.sh rollback`).
- Gravar a imagem no cartão (no Mac, com o cartão no leitor):
  ```bash
  ./mobile/scripts/make-rootfs-image.sh
  diskutil list                       # identifique o disco do cartão (ex.: disk4)
  diskutil unmountDisk /dev/diskN
  sudo dd if=build/devuan-mobile-cebu-rootfs.img of=/dev/rdiskN bs=4m
  ```
- O initramfs encontra `LABEL=devuan-rootfs` (`/dev/mmcblk1`), monta e inicia o
  Devuan. Sem cartão, cai no shell de diagnóstico.

### Opção B — userdata interno (APAGA TODOS OS DADOS DO ANDROID) ⚠️

- Requer confirmação explícita: apaga apps, fotos, mensagens, Signal, apps
  bancários etc. (o `/data` tem ~12 GB usados).
- Fluxo:
  ```bash
  ./mobile/scripts/extract-vendor-firmware.sh
  ./mobile/scripts/make-rootfs-image.sh --sparse   # build/devuan-mobile-cebu-rootfs.sparse.img
  ./mobile/scripts/switch-os.sh flash-rootfs-internal --erase-userdata
  ```
- A imagem esparsa (`img2simg`, aceita pelo `fastboot flash userdata`) evita
  transferir os blocos vazios. O `switch-os.sh` grava `userdata` e `boot_b` na
  mesma sessão de fastboot, com backup prévio do `boot_b` em `build/backup/`.
- Backup do `boot_b` stock já feito: `build/backup/boot_b-stock.img` (sha256
  `e3babc49…6bf4b`); `boot_a` stock em `build/backup/boot_a-stock.img`.

## Teste sem gravar (`fastboot boot`)

```bash
./mobile/scripts/build-kernel.sh
./mobile/scripts/build-bootimg.sh
./mobile/scripts/switch-os.sh backup
./mobile/scripts/switch-os.sh test-boot
```

- `test-boot` reinicia no bootloader e tenta `fastboot boot boot.img` (carrega o
  kernel na RAM, sem gravar). Alguns bootloaders Motorola recusam esse comando;
  nesse caso o script apenas volta ao Android.
- Se o kernel subir: a tela deve mostrar o diagnóstico/`fbcon` e o Mac deve
  enumerar um console USB (`/dev/cu.usbmodem*`). Ex.: `screen /dev/cu.usbmodemXXXX 115200`.
- Para voltar: `fastboot reboot` (ou segurar Power se travar).

## Gravar o kernel (`boot_b`)

```bash
./mobile/scripts/switch-os.sh flash-kernel
```

- Exige bateria ≥ 30% e cria backup de `boot_b` (e `boot_a`) em `build/backup/`
  antes de reiniciar no bootloader.
- `./mobile/scripts/switch-os.sh rollback` restaura o `boot_b` stock.

## Riscos conhecidos

- O kernel mainline para esta variante (painel DSBJ FT8006S + touch FocalTech
  FT8006S_AA) é **experimental**: os drivers foram portados nesta sessão e
  compilam, mas o primeiro boot em hardware é o teste decisivo. Se a tela não
  acender, o console USB ACM (initramfs) e o fbcon são as vias de diagnóstico.
- O driver de touch baixa firmware proprietário da Motorola que precisa ser
  extraído do próprio aparelho (`extract-vendor-firmware.sh`); ele não é
  redistribuído neste repositório.
- Sem criptografia/senha configurada no Devuan ainda; credenciais padrão do
  rootfs: `root/toor`, `devuan/devuan`.

## Comandos de emergência

- Entrar no bootloader manualmente: segure **Power + Volume Baixo**.
- Restaurar Android: `./mobile/scripts/switch-os.sh rollback` (com o aparelho no
  fastboot) ou `fastboot flash boot_b build/backup/boot_b-stock.img` e
  `fastboot reboot`.
- Se o slot `_b` falhar, o slot `_a` continua intacto:
  `fastboot --set-active=a` (o Android do slot A pode ser uma versão anterior).
