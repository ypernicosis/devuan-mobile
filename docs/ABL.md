# Como o ABL do Moto G9 Power inicia um Linux-only (análise + resultado validado)

Pesquisa feita em 27–28/12/2026 e **validada no aparelho**: o Moto G9 Power (cebu, XT2091-4)
inicia **direto no kernel Linux mainline pelo ABL da Motorola**, sem U-Boot e sem Android,
com o rootfs Devuan + Phosh em `userdata`, display, backlight, touch e GPU funcionando.
Este documento registra o que foi aprendido — inclusive as hipóteses que se mostraram
erradas — para que a instalação seja reproduzível.

Referências de código do bootloader: espelho público
[`Project-Aloha/mu_aloha_platforms`](https://github.com/Project-Aloha/mu_aloha_platforms)
(`Platforms/QcomModulePkg/`: `BootLib/BootLinux.c`, `BootLib/LocateDeviceTree.c`,
`BootLib/UpdateDeviceTree.c`, `Library/VerifiedBoot.c`, `Library/PartitionTableUpdate.c`).
O ABL real da Motorola (`MBM-3.0-cebu_retail-5a987d919e9-221115`) tem diferenças de
comportamento observadas empiricamente e anotadas abaixo.

## 1. Resumo do caminho que funciona

Layout Linux-only validado:

| Partição (eMMC) | Tamanho | Conteúdo no Linux-only |
|---|---|---|
| `boot_b` (mmcblk0p37) | 96 MiB | **boot.img v1** (legado): payload `gzip(Image mainline) + DTB mainline anexado`, ramdisk = initramfs (busybox ACM+ECM + firmware do touch), header_version=1, base `0x10000000`, kernel_offset `0x8000`, ramdisk_offset `0x01000000`, second_offset `0x00f00000`, tags_offset `0x100`, os_version `0.0.0`, os_patch_level `2028-09-21` |
| `dtbo_a` (p38), `dtbo_b` (p39) | 24 MiB cada | **descartadas** (`blkdiscard`; leitura = zeros) |
| `vbmeta_a`, `vbmeta_b`, `vbmeta_system_a/b` | 64 KiB cada | **vbmeta mínima Linux** gerada por `avbtool make_vbmeta_image --flags 3 --padding_size 65536` (válida, sem descritores Android) |
| `userdata` (p77) | 105,4 GiB | primeiros 4 GiB = rootfs Devuan ext4 `LABEL=devuan-rootfs`; cauda descartada |
| `boot_a` (p36), `recovery_a/b`, `metadata`, `misc`, `super` | — | **descartadas** (`blkdiscard`; zeros). `super` tinha system/vendor/product/system_ext do Android |
| Firmware/calibração: `modem_a/b`, `dsp_*`, `bluetooth_*`, `persist`, `fsg_*`, `modemst*`, `devinfo`, `abl_*`, `xbl_*`, `tz_*`, `hyp_*`, `devcfg_*`, `keymaster_*`, `cmnlib*`, `rpm_*`, `qupfw_*`, `uefisecapp_*`, `storsec_*`, `prov_*`... | — | **preservadas** (bootloader e firmware/calibração de hardware; não são “Android”) |

Atributos GPT do `boot_b` (bits 48..55 da entrada GPT): prioridade 3, `active=1`,
`retry=7`, `successful=1`, `unbootable=0`. O bit 60 (Motorola) e os bits 0..47 são
preservados; CRCs da tabela de partições e dos dois cabeçalhos GPT são recalculados.

## 2. O que NÃO funciona (testado no aparelho)

- **boot.img v2 com o DTB na seção `dtb` e `dtbo` apagado**: o ABL do cebu falha no
  `BootLinux` e volta ao fastboot em ~3–4 s, **mesmo com a imagem stock v2** (testado com
  `boot_b-stock.img` + `dtbo_b` zerado). Com `dtbo_b` stock válido a imagem stock v2 sobe
  (overlay Android se aplica ao DTB stock); com DTB mainline o overlay não aplica.
  Portanto o caminho “v2 + DTB embutido + dtbo apagado” descrito em versões anteriores
  deste documento **não funciona** no ABL da Motorola deste aparelho.
- **`nodtbo` no cmdline**: não é reconhecido por este ABL (existe em ABLs de outros
  aparelhos, ex. AYN Odin); não fez diferença.
- **DTBO customizado com overlay inofensivo** (`target-path = "/"`): a tentativa fez o
  ABL cair/retornar ao boot normal (o caminho de overlay com `libufdt`/`uFDT` da Motorola
  não se mostrou confiável para DTB mainline); não é necessário.
- **`fastboot erase dtbo_b` / `erase misc` / `erase userdata`**: o fastboot da Motorola
  recusa (`Permission denied` / `Preflash validation failed`). `fastboot flash dtbo_b
  zeros-4k` grava só 4 KiB; o resto da partição continua com lixo antigo. A remoção limpa
  é feita por `blkdiscard` dentro do Linux.
- **`fastboot flash userdata` (imagem sparse)**: recusado com `flash permission denied`
  no write. O rootfs foi gravado diretamente em `userdata` via `dd` a partir do Linux
  (initramfs) usando a rede USB ECM (stream TCP + gzip).
- **`fastboot boot` com slot `unbootable`**: retorna `Failed to load/authenticate boot
  image: Not Found`; após `fastboot --set-active=b` o slot volta a bootable.

## 3. Por que o formato v1 (gzip + DTB anexado) funciona

No `BootLinux.c`, para `HeaderVersion <= 1`:
- `UpdateKernelModeAndPkg` detecta o payload gzip (`is_gzip_package`);
- `GZipPkgCheck` descomprime o payload em `KernelLoadAddr` e obtém `DtbOffset` (offset do
  DTB anexado logo após o stream gzip);
- `DTBImgCheckAndAppendDT` chama `LoadAndValidateDtboImg` → com `dtbo` zerado o magic
  `0xd7b7ab1e` não confere → `FALSE` → caminho de **DTB anexado**:
  `DeviceTreeAppended(ImageBuffer+kernel, KernelSize, DtbOffset, ...)`. O DTB mainline
  não tem `qcom,board-id`/`qcom,pmic-id`; a checagem de compatibilidade falha e o código
  cai no fallback de **DTB único**: `SingleDtHdr = ImageBuffer + DtbOffset`;
  `fdt_check_header` confere; o código exige que **não haja outro FDT imediatamente após
  o DTB** (`NextDtHdr`), o que é garantido pelo padding de página zerado do boot.img;
  então copia o DTB para `DeviceTreeLoadAddr`.
- `UpdateDeviceTree` funciona com o DTB mainline (o `FdtPathOffsetEx` aceita `/memory` sem
  `@unidade`, atualiza `/memory@80000000` e `/chosen` com `bootargs`, `linux,initrd-start/end`,
  `rng-seed`/`kaslr-seed`). O `UpdateFstabNode` retorna `NOT_FOUND` sem efeito (não há
  `/firmware/android/fstab` no DTB mainline).
- O ABL então salta para o kernel com `x0 = DeviceTreeLoadAddr`; o ramdisk (initramfs) é
  copiado para `RamdiskLoadAddr`.

No aparelho, o cmdline final visto pelo kernel é:
`console=null console=null loglevel=7 rootwait rw audit=0 quiet androidboot.* ... rootwait ro init=/init ...`.
O ABL substitui nossos `console=` por `console=null` e acrescenta `quiet`; por isso o
console serial `ttyMSM0` não recebe logs nesse caminho e o acesso é pelo console USB
ACM (`ttyGS0`) e pelo fbcon/DRM. `rootwait rw audit=0` e o restante permanecem.

O `boot.img` v1 é gerado por `mobile/scripts/build-bootimg.sh` (que usa
`mkbootimg-v2.py --header_version 1` e monta `gzip(Image, mtime=0) + DTB`).

## 4. ARMADILHA do slot A/B (importante para não “brickar” o boot)

O ABL guarda o estado A/B nos **bits 48..55 dos atributos GPT** das entradas `boot_a` e
`boot_b` (`GetActiveSlot`/`FindBootableSlot`):
- bits 48–49: prioridade (0–3)
- bit 50: `active`
- bits 51–53: `retry_count` (0–7)
- bit 54: `successful`
- bit 55: `unbootable`

O Android marcava o slot como `successful` via `bootctl` HAL. **No Linux nada faz isso.**
Enquanto `successful=0`, cada boot normal decrementa o retry; depois de 7 boots o slot
fica `unbootable` e o ABL:
- tenta o slot alternativo (`boot_a`) — se `boot_a` foi apagado, mostra a tela vermelha
  **“No valid operating system could be found. The device will not boot.”**;
- se o outro slot tiver algo, cai no fastboot com “Boot Failed / No bootable A/B slot”.

Foi exatamente o que aconteceu após vários reboots de teste. Correção definitiva:
`mobile/scripts/mark-boot-successful.py` (executado como root no Linux) grava em `boot_b`:
prioridade 3, `active=1`, `retry=7`, `successful=1`, `unbootable=0`, preservando os demais
bits e atualizando as cópias primária e backup do GPT + CRCs. Com `successful=1`,
`FindBootableSlot` não decrementa mais o retry (verificado: atributos inalterados após
reboot). O `current-slot` continua `b`.

Para recuperar um aparelho que já caiu na tela vermelha: desligar (Power), segurar
Volume Baixo + Power até o fastboot do ABL, `fastboot --set-active=b` (zera retry para 7 e
reativa o slot), reiniciar no Linux e rodar o script acima.

## 5. vbmeta / AVB

`LoadImageAndAuthVB2` sempre roda `avb_slot_verify` mesmo com bootloader desbloqueado.
O resultado `VERIFICATION_ERROR` é tolerado (`ResultShouldContinue`), mas
`INVALID_METADATA` **não é**. Portanto:
- deixar `vbmeta_b` zerada/inválida quebra o boot;
- a `vbmeta_b` stock do Android (LineageOS, com descritores de boot/dtbo/recovery/system)
  funcionava por tolerância a erro de verificação, mas continha impressões digitais do Android;
- a solução Linux-only é uma vbmeta válida e vazia:
  `avbtool make_vbmeta_image --output vbmeta-linux-64k.img --flags 3 --padding_size 65536`
  (`flags=3` desabilita verity/verification; sem descritores), gravada em `vbmeta_a`,
  `vbmeta_b`, `vbmeta_system_a` e `vbmeta_system_b`. Validado: o ABL aceita e o Linux sobe.
  `vbmeta_system_b` stock já não era uma imagem vbmeta válida (não usada).

## 6. Limpeza definitiva do Android (dentro do Linux)

O fastboot da Motorola bloqueia apagar `super`, `metadata`, `misc`, `recovery_*` e
`userdata`. Rodando como root no Linux (initramfs ou Devuan), `blkdiscard` no eMMC
funciona em todas:

```bash
for p in boot_a dtbo_a dtbo_b recovery_a recovery_b metadata misc super; do
    blkdiscard -f /dev/disk/by-partlabel/$p
done
# userdata: rootfs ocupa os primeiros 4 GiB; descartar a cauda
dev=/dev/disk/by-partlabel/userdata
blkdiscard -f -o $((4*1024*1024*1024)) -l $(( $(blockdev --getsize64 $dev) - 4*1024*1024*1024 )) $dev
```

Depois gravar a vbmeta Linux nas quatro partições `vbmeta*`. Tudo isso está em
`mobile/scripts/ondevice-wipe-android.sh` e `mobile/scripts/mark-boot-successful.py`.
As partições de firmware/calibração (`modem_*`, `dsp_*`, `bluetooth_*`, `persist`,
`fsg_*`, `modemst*`, `devinfo`, `abl_*`, `xbl_*`, etc.) **não** devem ser apagadas.

## 7. Evidências

- `docs/evidence/phone-abl-boot-dmesg.log` — boot completo pelo ABL: simpledrm, LCDB,
  painel/DSI (`msm_dpu bound`), backlight AW99703, touch FocalTech (firmware 52.028 B →
  PRAM, `chip id 0x86`, `fts_ts` como `input0`), GPU (a630_sqe + a610_zap), eMMC HS200,
  ext4 `mmcblk0p77` montado, switch_root.
- `docs/evidence/phone-phosh-live.png` — lock screen do Phosh capturado no aparelho.
- Estado do aparelho em 28/12/2026 (conferido por SSH): `uname -r` =
  `7.4.0-rc6-next-20261207-ge45bcbdcf3c7`, `phosh`/`phoc` rodando, `fts_ts` pronto,
  `boot_b` GPT `0x107f000000000048` (prio 3, active, retry 7, successful),
  `boot_a` `0x102a000000000048` (inativo), partições Android lendo zeros.

## 8. Ferramentas relacionadas

- `mobile/scripts/build-bootimg.sh` — gera o boot.img v1 correto.
- `mobile/scripts/make-linux-vbmeta.sh` — gera `build/vbmeta-linux-64k.img`.
- `mobile/scripts/ondevice-wipe-android.sh` — limpeza Linux-only no aparelho.
- `mobile/scripts/mark-boot-successful.py` — marca `boot_b` successful no GPT.
- `mobile/scripts/wipe-android.sh` — parte de fastboot (grava boot_b, zera dtbo, ativa slot).
- `mobile/scripts/build-initramfs.sh` — inclui o firmware do touch no initramfs (o driver
  embutido faz probe antes do `switch_root`; sem o firmware no initramfs o probe falha com
  `-ENOENT`).
