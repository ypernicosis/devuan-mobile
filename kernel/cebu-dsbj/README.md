# Suporte mainline ao Moto G9 Power (cebu) — variante DSBJ FocalTech FT8006S

Série de patches sobre a árvore mainline de Val Packett
([`valpackett/linux-qclaptops`](https://github.com/valpackett/linux-qclaptops),
branch `uwu-next`, base fixada no commit
`b97bcfe6f197f8b796f26c2c7fffd94893807fe0` — Linux 7.4.0-rc6), que já contém o
suporte básico ao SM6115 e à variante **Tianma/Novatek NT36525B** do Moto G9 Power.

Esta série adiciona a variante **DSBJ FocalTech FT8006S** — a do aparelho alvo
deste projeto (`msm_drm.dsi_display0=qcom,mdss_dsi_ft8006s_dsbj_video`, touch
`fts_ts` FocalTech FT8006S_AA em SPI0).

## Patches

| # | Arquivo | Conteúdo |
|---|---|---|
| 1 | `0001-dt-bindings-display-panel-Add-FocalTech-FT8006S-DSBJ.patch` | binding YAML `focaltech,ft8006s-dsbj` (compatíveis `focaltech,ft8006s-dsbj-cebu` / `focaltech,ft8006s`) |
| 2 | `0002-drm-panel-Add-driver-for-FocalTech-FT8006S-DSBJ-pane.patch` | driver DRM `drivers/gpu/drm/panel/panel-focaltech-ft8006s.c` + Kconfig/Makefile + MAINTAINERS |
| 3 | `0003-arm64-dts-qcom-Add-Moto-G9-Power-DSBJ-FT8006S-varian.patch` | `arch/arm64/boot/dts/qcom/sm6115-motorola-cebu-dsbj.dts` + Makefile |
| 4 | `0004-input-touchscreen-Add-FocalTech-FT8006S-AA-SPI-touchs.patch` | binding + driver `drivers/input/touchscreen/focaltech-ft8006s-ts.c` (experimental, ver abaixo) |

Aplicação e build: `mobile/scripts/build-kernel.sh` (clona a árvore no volume Docker
`devuan-mobile-kernel`, aplica os patches com `git am`, mescla
`boards/kernel-configs/cebu.fragment` sobre `make defconfig` e compila `Image.gz` +
`sm6115-motorola-cebu-dsbj.dtb`).

## Painel DSBJ FT8006S (patch 2/3)

- **Origem dos dados:** DTSI downstream
  `arch/arm64/boot/dts/vendor/qcom/dsi-panel-moto-ft8006s-dsbj-hdplus-video.dtsi`
  (`qcom,mdss_dsi_ft8006s_dsbj_video` / `mipi_mot_vid_dsbj_720p_678`), da árvore
  `moto-sm6115/kernel_motorola_sm6115_base` (staging/lineage-18.1). A sequência de
  init tem **114 comandos** e foi convertida mecanicamente para chamadas
  `mipi_dsi_dcs_write_seq_multi()` (escritas DCS longas `0x39` → DCS long write;
  `0x05` → DCS short write), mantendo ordem, dados e delays (120 ms após sleep-out,
  10 ms após CABC off).
- **Modo de vídeo:** 720×1640 @ 60 Hz, 4 lanes, RGB888, `MIPI_DSI_MODE_VIDEO`
  (non-burst, sync event — `h-sync-pulse = 0` no downstream).
  Timings: hfp 45, hsw 16, hbp 45 (htotal 826); vfp 140, vsw 8, vbp 106
  (vtotal 1894); clock 93863 kHz. Dimensões físicas 69×158 mm.
- **Alimentação:** `vddi` (pm6125_l9a, 1,8 V), `avdd` (pmi632_lcdb_ldo, 6 V),
  `avee` (pmi632_lcdb_ncp, 6 V). Backlight pelo `aw99703` via I²C (o mesmo nó do
  DTSI comum do cebu); fallback de brilho DCS (0x51, 2 bytes, máx. 2047, padrão
  0x0666) quando não há phandle `backlight`.
- **Reset:** o downstream mantém a linha de reset do painel sempre alta
  (`qcom,mdss-dsi-reset-always-high`, `reset-sequence = <1 35>, <1 5>`) e usa o
  GPIO 66 apenas para o reset do touch. O DTS desta variante **não** declara
  `reset-gpios` no painel (o driver o trata como opcional).
- **Validação:** o driver compila sem warnings (`-Werror` não usado, mas sem
  avisos) e o DTB é gerado pelo `dtc` do kernel. Ainda **não foi testado em
  hardware** (ver "Riscos e o que validar no primeiro boot").

## Touch FocalTech FT8006S_AA (patch 4)

- **Downstream de referência:** `drivers/input/touchscreen/focaltech_0flash_mmi/`
  (`focaltech_spi_v1_1.c`, `focaltech_flash_ft8006s.c`, `focaltech_core.c`) e
  `bengal-cebu-touchscreen-overlay.dtsi` (SPI0, IRQ GPIO 67, reset GPIO 66,
  8 MHz, `focaltech,name = "ft8006ss_aa"`).
- **Por que um driver novo:** não existe driver mainline para esse controlador.
  O FT8006S_AA é "0flash": **não tem flash interna**; no boot o Android baixa
  `/vendor/firmware/focaltech_ts_fw_dsbj.bin` (131072 bytes, sha256
  `ef263015a436d9c25dfdc470b30244d4014901a385aaf8b384436c14b0193748`) para a
  PRAM via SPI, confere o ECC calculado pelo chip e inicia o firmware
  (`0x08`). Só depois o touch reporta.
- **O que o driver faz:** protocolo SPI v1.1 (pacotes de status `0x05`, comando
  `0xC0`, dados `0x3F`, CRC-16 Kermit), leitura de ID em modo boot (`0x55 0xAA`
  + `0x90` → `0x86 0x32`), download do firmware (`AD` endereço / `AE` dados /
  `CC` ECC / `CE`/`CD` leitura do ECC / `08` start), depois leitura de 90 bytes
  do registrador `0x01` a cada interrupção e reporte MT-B de 10 toques.
- **Firmware:** o arquivo proprietário **não é versionado** neste repositório.
  Extraia do próprio aparelho com `mobile/scripts/extract-vendor-firmware.sh`
  (via `adb root`) e instale em
  `/lib/firmware/qcom/sm6115/Motorola/cebu/focaltech_ts_fw_dsbj.bin` no rootfs.
- **Validação:** compila (teste de build) mas **não foi testado em hardware**;
  é o componente mais sujeito a ajustes no primeiro boot (timings do download,
  CRC, parsing dos relatórios).

## Riscos e o que validar no primeiro boot

1. **Painel:** confirmar que o DSI link sobe (log do DRM/DSI no console), que a
   sequência de init é aceita e que há imagem no painel (fbcon/console
   `console=tty0`). Se a tela ficar preta: conferir reset (GPIO 82 alto?),
   reguladores `vddi`/`lcdb`, `aw99703` (I²C1) e flags de modo DSI.
2. **Touch:** confirmar `request_firmware`, download sem erro de ECC, IRQ e
   eventos em `/dev/input/event*` (testar com `evtest`).
3. **USB gadget:** o console USB ACM (`ttyGS0`) e a rede ECM (`usb0`) são a
   principal via de diagnóstico enquanto tela/touch não estiverem confiáveis.
4. **Sem rootfs ainda:** o initramfs cai em shell de diagnóstico se não achar
   um sistema de arquivos com rótulo `devuan-rootfs` (microSD ou userdata).
