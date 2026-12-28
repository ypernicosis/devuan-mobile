# Como o ABL do Moto G9 Power aceita um Linux-only (análise do bootloader)

Pesquisa feita em 27/12/2026 para entender por que o kernel mainline não subia pelo
boot normal do celular e qual é o layout **correto** para um aparelho só com Linux
(sem Android). O ABL (Android Bootloader, o `abl_a/abl_b` do Moto G9 Power) é um
aplicativo UEFI da Qualcomm; o código do `QcomModulePkg` usado como referência é o
espelho público [`Project-Aloha/mu_aloha_platforms`](https://github.com/Project-Aloha/mu_aloha_platforms)
(`Platforms/QcomModulePkg/`), que implementa o mesmo fluxo do ABL desta geração
(SM6115/SM4250, boot.img header v2). O ABL da Motorola de 2021 pode ter patches
próprios, mas o comportamento observado no aparelho bate com esse código.

## 1. Fluxo de boot normal do ABL

`Application/LinuxLoader/LinuxLoader.c`:

1. `LoadImageAndAuth(&Info)` → `VerifiedBoot.c:LoadImageAndAuthVB2()`:
   - Valida o header do boot.img (`CheckImageHeader`: magic `ANDROID!`,
     `kernel_size`, `ramdisk_size`, `page_size`, `dtb_size` no v2);
   - Com AVB (vbmeta) pede as partições `boot` e `dtbo` (e `vendor_boot` só em
     header v3). Com o bootloader desbloqueado (`AllowVerificationError`), falhas de
     assinatura são toleradas — mas as partições ainda são **carregadas** em
     `Info.Images[]` (`boot_b`, `dtbo_b`).
2. `BootLinux(&Info)` → `BootLib/BootLinux.c`:
   - `UpdateBootParamsSizeAndCmdLine()` lê tamanhos e a cmdline do header;
   - `UpdateKernelModeAndPkg()` detecta kernel gzip ou `Image` arm64 (magic
     `ARM\x64` = 0x644d5241 em 0x38; sem esse magic o ABL trata como kernel 32-bit);
   - `UpdateBootParams()` calcula `KernelLoadAddr` (região "Kernel" do mapa de
     memória UEFI + `KERNEL_64BIT_LOAD_OFFSET` 0x80000), `RamdiskLoadAddr` e
     `DeviceTreeLoadAddr`;
   - `GZipPkgCheck()` descomprime kernels gzip e confere
     `ImageSize <= DeviceTreeLoadAddr - KernelLoadAddr`;
   - **`DTBImgCheckAndAppendDT()`** (o ponto crítico, ver §2);
   - `UpdateCmdLine()` acrescenta `androidboot.*` e parâmetros do vbmeta;
   - `LoadAddrAndDTUpdate()` → `UpdateDeviceTree()` (em `UpdateDeviceTree.c`):
     - preenche o nó `/memory` com o mapa de RAM do SMEM (o DTB mainline pode ter
       `reg` zerado; o ABL sobrescreve);
     - exige os nós `/memory` e `/chosen` (busca por caminho via libfdt, que aceita
       omitir o `@unidade`); adiciona `bootargs`, `rng-seed`, `kaslr-seed`,
       `linux,initrd-start/end` e atualiza `/firmware/android/fstab` (se existir);
     - copia o initramfs para `RamdiskLoadAddr`;
   - desliga os boot services UEFI e salta para o kernel:
     `LinuxKernel(DeviceTreeLoadAddr, 0, 0, 0)`.

## 2. O ponto crítico: DTB embutido × partição `dtbo`

Em `DTBImgCheckAndAppendDT()` (`BootLinux.c`):

- Para header v2, o ABL calcula o offset do DTB dentro do boot.img:
  `page_size * (1 + páginas(kernel) + páginas(ramdisk) + páginas(second) + páginas(recovery_dtbo))`,
  e `ImageSize = dtb_size + offset`.
- Em seguida chama `LoadAndValidateDtboImg()` (`PartitionTableUpdate.c`), que
  carrega a partição **`dtbo`** (`dtbo_b` no slot ativo) e valida a tabela DTBO
  (magic `0xd7b7ab1e`, header 32 bytes, entrada 32 bytes):
  - **dtbo válido** → `DtboImgInvalid = TRUE` → caminho de **overlay**:
    1. `GetSocDtb()` (`LocateDeviceTree.c`) varre os DTBs no boot.img e exige um
       DTB com `qcom,msm-id` compatível (`SOC_MATCH`);
    2. `GetDtboNeeded()` devolve a global `DtboNeed` (começa `TRUE`; só vira
       `FALSE` se `CheckAllBitsSet(DtMatchVal)` — e `ALL_BITS_SET` exige
       `SOC_MATCH`, `VARIANT_MATCH`, `SUBTYPE_EXACT_MATCH`, `FOUNDRYID_EXACT_MATCH`,
       **16 bits de modelo exato de PMIC** (`PMIC_MATCH_EXACT_MODEL_IDX0..15`) e
       `SOFTSKU_EXACT_MATCH`). Na prática é inatingível para o DTB stock do cebu;
       ou seja, **com dtbo válido o ABL sempre tenta aplicar o overlay**;
    3. `GetBoardDtb()` acha a entrada do dtbo compatível com a placa e
       `ApplyOverlay()` roda `ufdt_install_blob()` + `ufdt_apply_multi_overlay()`.
       O fragmento do `dtbo_b` stock (152.085 bytes, tabela com 1 entrada) é um
       overlay Motorola com `compatible = "qcom,bengal-cebu", "qcom,bengal-moto",
       "qcom,bengal"; qcom,msm-id = <0x1bc 0x10000>; qcom,board-id = <0x00 0xa000>`
       e dezenas de `fragment@N` que apontam (via `__fixups__`) para nós/labels do
       DTB Android stock. Aplicar isso sobre o DTB mainline falha → `BootLinux()`
       retorna erro → o ABL volta ao fastboot (ou fica no logo, no boot normal).
  - **dtbo ausente ou inválido** → `DtboImgInvalid = FALSE` → caminho de **DTB
    único ("single appended DTB")**:
    `DeviceTreeAppended()` tenta casar entradas; sem match, o ABL verifica se há
    um único FDT no offset do DTB (sem um segundo FDT logo em seguida) e faz
    `CopyMem(DeviceTreeLoadAddr, SingleDtHdr, totalsize)`. É o caminho previsto
    para imagens não-Android/GSI cujo DTB já é completo. Foi o que aconteceu
    quando zeramos o início do `dtbo_b` (magic inválido): o ABL aceitou o DTB
    mainline e o U-Boot subiu.

### Por que `dtbo` existe e por que remover é o certo aqui

O `dtbo_a/dtbo_b` é um mecanismo **do Android**: o DTB do boot.img seria um DTB
genérico de SoC e o dtbo adiciona a configuração da placa (display, touch, PMIC,
termal etc.) por overlay. O DTB mainline do cebu já é completo (display DSBJ,
touch, PMIC, etc.), então o overlay Android não só é desnecessário como
incompatível. Num aparelho **só com Linux**, as partições `dtbo_*` devem ser
apagadas (não é contorno: é remover um artefato do Android; o ABL tem caminho
explícito para boot.img com DTB embutido quando não há DTBO válido).

## 3. Outras descobertas no aparelho

- **`fastboot boot` do ABL** funciona para imagens stock (e para o boot.img stock
  remontado); com payload custom + DTB mainline + dtbo válido ele retorna ao
  fastboot em ~4 s porque `CmdBoot` → `BootLinux` retorna erro (o mesmo overlay
  acima).
- **`fastboot flash recovery_b`** pelo ABL é recusado com
  `(bootloader) Preflash validation failed` (proteção da Motorola para essa
  partição; `boot_b` e `dtbo_b` aceitam imagens custom). Não precisamos de
  `recovery_*` num aparelho Linux-only.
- **Retry de slot A/B**: cada tentativa de boot normal que falha decrementa
  `slot-retry-count:_b` (e pode marcar o slot como não-bootável). Ao remover o
  Android, `misc`/metadados A/B devem ser limpos (ou `fastboot --set-active=b`
  após restaurar o slot).
- O **console de vídeo do U-Boot** funciona no painel DSBJ via
  `simple-framebuffer` (`/chosen/framebuffer@5c000000`) — foi assim que vimos o
  log do `bootflow scan` na tela. O kernel mainline, quando chegar ao fbcon
  (`console=tty0`), deve mostrar os logs no mesmo framebuffer.

## 4. Layout Linux-only proposto (Android removido por completo)

| Partição (eMMC) | Tamanho | Ação no Linux-only |
|---|---|---|
| `dtbo_a`, `dtbo_b` | 24 MiB cada | **apagar** (sem overlay Android; ABL usa o DTB do boot.img) |
| `super` | 9,09 GiB | **apagar** (é o system/vendor/product/system_ext do Android) |
| `metadata` | 16 MiB | apagar (criptografia FBE do Android) |
| `misc` | 384 KiB | apagar (metadados de slot/retry do ABL) |
| `recovery_a`, `recovery_b` | 100 MiB cada | apagar (Android recovery; também bloqueada por preflash) |
| `vbmeta_a/b`, `vbmeta_system_*` | — | apagar/ignorar (unlocked tolera AVB) |
| `userdata` | 105 GiB | vira o **rootfs Devuan** (ext4, rótulo `devuan-rootfs`) |
| `boot_b` | 96 MiB | **boot.img v2 mainline** (kernel + DTB embutido + initramfs) |
| `boot_a` | 96 MiB | apagar/ignorar (ou manter backup do stock) |

`system_a/vendor_a/product_a/system_b/...` são partições lógicas dentro de
`super` — apagar `super` já elimina todas.

Opcionalmente, depois de o Linux estar rodando, o GPT pode ser reescrito
(`sgdisk`/`parted` no próprio Devuan) para transformar `super`/`userdata` num
layout simples (ex.: `boot` + `rootfs`), mas isso não é necessário para o ABL
aceitar o boot: o ABL só precisa do `boot_b` válido e de nenhum `dtbo` válido.

## 5. Procedimento limpo

1. No fastboot do ABL (Power + Volume Baixo):
   - gravar zeros (ou `fastboot erase`, quando aceito) em `dtbo_a` e `dtbo_b`;
   - gravar `devuan-mobile-cebu-boot.img` em `boot_b`;
   - testar o boot normal → kernel mainline deve subir (initramfs com console USB
     ACM/ECM).
2. Apagar o resto do Android (fastboot ou, já no Linux, `blkdiscard`/`wipefs`):
   `super`, `metadata`, `misc`, `recovery_*`, `vbmeta*`.
3. Gravar a imagem ext4 do rootfs Devuan em `userdata` (`fastboot flash userdata
   rootfs.img`, esparsa ou raw) ou deixar o initramfs formatar `userdata` e
   extrair o rootfs.
4. Reiniciar: ABL → `boot_b` (v2, DTB embutido, sem dtbo) → `UpdateDeviceTree`
   preenche `/memory` → kernel mainline → initramfs → `switch_root` no rootfs
   (`LABEL=devuan-rootfs`).

## 6. Fontes

- `Project-Aloha/mu_aloha_platforms`: `Platforms/QcomModulePkg/Application/LinuxLoader/LinuxLoader.c`,
  `Library/BootLib/{BootLinux.c,LocateDeviceTree.c,UpdateDeviceTree.c,UpdateCmdLine.c,PartitionTableUpdate.c}`,
  `Library/FastbootLib/FastbootCmds.c`, `Library/avb/VerifiedBoot.c`,
  `Include/Library/LocateDeviceTree.h`.
- Backups do aparelho: `build/backup/dtbo_b-stock.img` (tabela DTBO + fragmento
  `qcom,bengal-cebu`), `build/backup/boot_b-stock.img` (header v2, DTB stock
  319.775 bytes), `build/backup/boot_a-stock.img`, `build/backup/dtbo_a-stock.img`.
- Testes no aparelho em 27/12/2026: `fastboot boot` stock OK; `fastboot boot`
  custom + dtbo válido → volta ao fastboot em ~4 s; `dtbo_b` zerado +
  `boot.img` U-Boot → U-Boot sobe e expõe fastboot (`USB download gadget`,
  serial 1183543719); log do U-Boot obtido com `fastboot oem console` e pela tela
  (`simple-framebuffer`).
