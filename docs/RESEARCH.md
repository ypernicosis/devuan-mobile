# Pesquisa e referências upstream

Coletado em 27/12/2026 durante o desenvolvimento do perfil `motorola-cebu`.

## 1. Devuan e o fork do arm-sdk

- **Upstream do fork:** <https://github.com/devuan/arm-sdk> (último commit real `dc7b9cf`,
  "Update libdevuansdk revision", 2021). Toolkit em zsh + `libdevuansdk` (submódulo
  `parazyd/libdevuansdk`) com boards para pinephone, pocophone-f1, raspberry-pi, etc.
  Não havia board para nenhum Motorola nem suporte a Phosh/UI móvel.
- **Fork criado:** `ypernicosis/arm-sdk` renomeado para
  [`ypernicosis/devuan-mobile`](https://github.com/ypernicosis/devuan-mobile), mantendo a
  rede de forks (`isFork: true`, parent `devuan/arm-sdk`).
- **Devuan 6 Excalibur** é a stable atual (anúncio de 02/11/2025; `Release` de
  `https://packages.devuan.org/merged/dists/excalibur/Release` mostra `Suite: stable`,
  `Codename: excalibur`, incluindo `arm64`). O arm-sdk upstream é antigo demais para
  gerar Excalibur com Phosh; por isso o fork adiciona a toolchain `mobile/` baseada em
  Docker `linux/arm64` + `debootstrap` + overlay, mantendo o board no formato arm-sdk.
- **Pacotes relevantes no Excalibur arm64** (índice `main/binary-arm64/Packages.xz`):
  `phosh 0.46.0-3+deb13u1`, `phoc 0.46.0-1`, `phrog 0.46.0-2`,
  `phosh-osk-stub 0.46.0-1`, `squeekboard 1.43.1-1`, `seatd 0.9.1-1`,
  `elogind 255.17-2`, `eudev 3.2.14-4` (via pacote transitório `udev`), `phosh-core 46.1`,
  `phosh-phone 46.1`, `gnome-calls 48.2-1`, `chatty 0.8.7-2`,
  `network-manager 1.52.1-1devuan1`, `modemmanager 1.24.0-1+deb13u1`.
- **Detalhe do keyring:** o pacote `devuan-keyring 2025.08.09` não contém a chave que
  assina o `InRelease` do Excalibur (`B3982868D104092C`, "Devuan Release Signing
  (Excalibur)"). O keyring oficial atualizado está em
  <https://files.devuan.org/devuan-archive-keyring.gpg> e é embutido em
  `mobile/docker/devuan-archive-keyring.gpg`.
- **Systemd:** o rootfs resultante não tem o pacote `systemd` (init é `sysvinit-core`,
  com `eudev`, `elogind`, `seatd`). O único pacote com "systemd" no nome é
  `systemd-standalone-sysusers` (utilitário avulso usado por pacotes Debian para criar
  usuários de sistema; não é o gerenciador de serviços).

## 2. Projetos mobile de referência

- **Movuan** (<https://gitlab.com/l2385/movuan/movuan-recipes>): receitas `debos` para
  Devuan Daedalus mobile com Phosh/Plasma/Sway. Dispositivos qcom: sdm670, sdm845,
  sm7225 — **não** tem cebu. Serviu de referência para lista de pacotes Phosh,
  `phrog` vs `phog` (Excalibur usa `phrog`) e organização de overlays/init.d.
- **postmarketOS pmaports:** não há device package para `motorola-cebu` no clone
  consultado.
- **Mobian:** referência de UX mobile Debian (Phosh), não usado diretamente.

## 3. Moto G9 Power (`cebu`) em kernel mainline

- **Wiki Nura** (`https://wiki.nura.eco/api.php?action=parse&page=Motorola_Moto_G9_Power_(motorola-cebu)&prop=wikitext&format=json`):
  - booting: yes, packaged: no; status "basic DTS sent to LKML".
  - Funciona (mainline): flashing, USB net, eMMC, SD, bateria, tela, touch, 3D,
    Wi-Fi/BT, OTG, haptics.
  - Não funciona/desconhecido: áudio (N), câmera (N), GPS (U), chamadas/SMS/dados (U),
    sensores (N), FDE (U).
- **Série LKML de Val Packett** (09/11/2026, espelho
  `https://lkml.iu.edu/hypermail/linux/kernel/2611.1/04955.html`):
  `[PATCH 0/6] arm64: dts: qcom: Add Moto G9 Play (guamp) / Power (cebu)`.
- **Árvore `valpackett/linux-qclaptops`, branch `uwu-next`** (árvore consultada via API
  do GitHub):
  - `arch/arm64/boot/dts/qcom/sm6115-motorola-cebu.dtsi` (base comum; backlight AW99703).
  - `arch/arm64/boot/dts/qcom/sm6115-motorola-cebu-tianma.dts`:
    `model = "Motorola Moto G9 Power (Tianma)"`,
    `compatible = "motorola,cebu-tianma", "motorola,cebu", "qcom,sm6115"`;
    painel `tianma,nt36525b-cebu` / `novatek,nt36525b`; touchscreen SPI
    `novatek,nt36525b-ts` (driver `novatek-nvt-ts`, patch "Input: novatek-nvt-ts: Add
    nt36525b"); `touchscreen-size-x = 720`, `-y = 1640`.
  - Patch series inclui ainda bateria/fuel gauge/charger, haptics e "Add touchscreen".
  - **Não há DTS nem driver para a variante DSBJ/FocalTech FT8006S com touch `fts_ts`**.

## 4. Unidade alvo (XT2091-4) — fatos coletados via adb

- `ro.product.model = moto g(9) power`, `ro.product.device = cebu`,
  `ro.boot.hardware.sku = XT2091-4`, carrier `retbr`.
- SoC SM6115 (`bengal`), Adreno 610, 4 GB RAM, 128 GB, tela 720×1640, densidade 280.
- ROM atual: LineageOS `23.0-20260131-NIGHTLY-cebu` (Android 16, SDK 36, `userdebug`
  `BP2A.250805.005`), kernel
  `4.19.325-cip127-st11-perf-gf15ef248ece8 #1 SMP PREEMPT Sat Jan 31 03:36:20 UTC 2026 aarch64`.
- Bootloader desbloqueado (`ro.boot.verifiedbootstate=orange`), slot ativo `_b`,
  partições A/B dinâmicas: `boot_a/b` 98.304 KB, `recovery_a/b`, `dtbo_a/b`, `super`
  9.534.464 KB, `userdata` ~105 GB livres, sem `vendor_boot`.
- Painel no cmdline: `qcom,mdss_dsi_ft8006s_dsbj_video` (FocalTech FT8006S/DSBJ).
- Touchscreen: `fts_ts` em `/dev/input/event2` (SPI `spi0.0`), `INPUT_PROP_DIRECT`,
  BTN_TOUCH, ABS_MT_SLOT/TOUCH_MAJOR/POSITION_X(0..720)/POSITION_Y(0..1640)/
  TRACKING_ID/PRESSURE (protocolo MT tipo B).
- GPU/DRM: `/dev/dri/card0` (`msm_drm`, 4.19) + `/dev/dri/renderD128`; conector
  `card0-DSI-1` `connected`, modo `720x1640x60x149663vid`; **sem** `/dev/fb*`.
- `adb root` funciona (`uid=0`, contexto `u:r:su:s0`), SELinux `Enforcing`.
- **Limitação do kernel Android no chroot:** o `msm_drm` 4.19 do LineageOS não expõe
  `DRM_CAP_DUMB_BUFFER` (weston: `ERROR: DRM device 'card0' is not a KMS device.`;
  wlroots: `DRM dumb buffers not supported`), o `SurfaceFlinger` detém o DRM master e não
  existe `/dev/tty0`/VT (o `seatd` não consegue ativar sessão VT). Por isso o teste de UI
  no chroot usa `WLR_BACKENDS=headless` + `WLR_RENDERER=pixman` e captura com `grim`.
- **Cabeçalho do `boot_b` stock** (dump de `/dev/block/by-name/boot_b`, 100.663.296 bytes):

  | Campo | Valor |
  |---|---|
  | magic / header_version | `ANDROID!` / 2 |
  | page_size | 4096 |
  | kernel_size / kernel_addr | 0x1e3e818 / 0x00008000 |
  | ramdisk_size / ramdisk_addr | 0x1a2ec3 / 0x01000000 |
  | second_size / second_addr | 0 / 0 |
  | tags_addr | 0x00000100 |
  | dtb_size / dtb_addr | 0x4e11f / 0x01f00000 |
  | os_version | 0x200001a1 (16.0.0, patch 2026-01) |
  | header_size | 1660 |

  Esses valores estão em `boards/motorola-cebu.sh` para o `mkbootimg` do boot.img v2.

## 5. Lacunas e próximos passos técnicos

1. **Painel FT8006S (DSBJ)**: portar driver DRM (provavelmente `panel-focaltech-*` ou
   `panel-novatek-*` conforme controlador) usando como referência os painéis FocalTech
   FT8006S existentes em kernels downstream qcom e a série mainline de painéis DSI
   (por exemplo `panel-novatek-nt36672a`, `panel-visionox-rm69299`). Adicionar binding
   `focaltech,ft8006s-dsbj-cebu` e DTS `sm6115-motorola-cebu-dsbj.dts`.
2. **Touch FocalTech SPI `fts_ts`**: verificar se existe driver mainline (FocalTech SPI)
   ou portar o driver downstream; adicionar nó SPI em `qup_spi0` (o nó Tianma existente
   serve de modelo).
3. **Initramfs/boot**: gerar `boot.img` v2 com `mkbootimg` + DTB correto, testar primeiro
   com `fastboot boot` (se o bootloader Motorola permitir) e só depois gravar `boot_b`
   com backup do stock (com consentimento explícito do dono).
4. **Rootfs no aparelho**: usar partição lógica/arquivo em `userdata` (ext4 em loop) ou
   reparticionar; manter Android dual-boot se possível.
5. **Áudio/câmera/celular**: acompanhar o trabalho mainline (Nura/LKML); o rootfs já
   inclui `pipewire`, `wireplumber`, `modemmanager`, `chatty`, `gnome-calls`.
