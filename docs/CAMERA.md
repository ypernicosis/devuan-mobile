# Câmera do Moto G9 Power (cebu) — estado e mapa para continuar

Estado em 29/12/2026: **parcial**. O controlador de câmera do SM6115 já
funciona no mainline (patches `0020`/`0021`), mas **nenhum sensor tem driver**;
ainda não tira foto. Este documento guarda o mapa de hardware levantado do DT
downstream (`moto-sm6115/kernel_devicetree`,
`vendor/qcom/camera/bengal-camera-sensor-mot-cebu-overlay.dtsi`) para a próxima
etapa.

## O que já funciona

- `qcom-camss` (CAMSS SM6115: CSIPHY 3ph, CSID, VFE) e `i2c-qcom-cci` probeiam:
  `/dev/media0`, `/dev/video0..`, `/dev/i2c-0..2`, drivers em
  `/sys/bus/platform/drivers/{qcom-camss,i2c-qcom-cci}`.
- DTS: `camss@5c11000`, `cci@5c1b000`, pinmux CCI e endpoints
  `camss_port0/2` em `sm6115.dtsi`; `&camss { vdd-csiphy-1p2 = pm6125_l18a }`
  e `&cci` ligados no `cebu.dtsi`.
- Nenhum sensor aparece no media graph porque faltam os nós I2C dos sensores
  (endereço + endpoints CSI) e os drivers V4L2.

## Sensores e pinos (DT downstream do cebu)

| Sensor | Papel | CSIPHY | CCI master | MCLK | Reset / PWDN | EEPROM | Observações |
|---|---|---|---|---|---|---|---|
| **OV64B** | principal 64 MP | 0 | 0 | GPIO20 (24 MHz) | GPIO18 (reset); DVDD_SEL GPIO80 | eeprom0 | atuador AF (AFVDD GPIO25), flash main; 4-lane provável |
| **OV16A1Q** | frontal 16 MP | 1 | 0 | GPIO27 (24 MHz) | GPIO24 (reset); DVDD_SEL GPIO80 | eeprom1 | comentário do DT: "ov16a1q & s5k4h7 front" |
| **OV02B1B** | profundidade 2 MP | 2 | 1 | GPIO28 (24 MHz) | GPIO68 (reset) | eeprom2 | sem flash; compartilha CSIPHY2 com a macro |
| **OV02B10** | macro 2 MP | 2 | 1 | GPIO21 (24 MHz) | GPIO19 (PWDN) | eeprom3 | atuador macro (AFVDD GPIO25), flash macro |

Reguladores/GPIOs de alimentação (fragmento 45 do DTBO stock):

- `camera_iovdd` 1,8 V — enable GPIO108 (GPIO_ACTIVE_HIGH), `vin =` sempre ligado;
- `camera_rear_main_macro_afvdd` 2,8 V — GPIO25;
- `camera_depth_macro_avdd` 2,8 V — GPIO26;
- `camera_rear_main_front_avdd` 2,8 V — GPIO103;
- `camera_rear_main_front_dvdd` 1,2 V — GPIO107 (`vin` externo);
- `cam_clk` vem do `gcc_camss_top_gdsc` (GDSC do topo da câmera).

O DT downstream **não traz o endereço I2C dos sensores** (o HAL proprietário
Qualcomm sabe qual sensor está em cada slot/CCI). Os endereços e as sequências
de init estão nos blobs de câmera do vendor (não estão no rootfs atual; o
`super`/vendor Android foi apagado). Alternativas: obter os blobs em
`TheMuppets/proprietary_vendor_motorola_cebu` (GitHub) ou usar drivers de
outras árvores como referência.

## Referências de drivers existentes

- **OV64A40** (não é o OV64B, mas mesma família/arquitetura de registros):
  `drivers/media/i2c/ov64a40.c` no mainline 7.4 (Arducam/Ideas On Board) — útil
  como modelo de driver CCI/controls/modos.
- **OV64B**: existem drivers out-of-tree (ex.: árvore NVIDIA Tegra, sensores
  OV64B40 de módulos Qualcomm) com tabelas de init; é preciso portar/validar
  para o OV64B do cebu (resolução nativa 9248×6944, 4-lane, 24 MHz XCLK).
- **OV16A1Q**: há driver de referência em árvores Rockchip
  (`mitokohaku/kernel-rockchip`, commit `1296e0f media: i2c: ov16a1q`).
- **OV02B10 / OV02B1B**: sem driver mainline conhecido; precisam de driver
  mínimo V4L2 + tabela de init (2 MP, 1-2 lane).
- **libcamera / Megapixels**: pipeline Qualcomm CAMSS + software ISP ainda não
  está integrado no rootfs; para fotos básicas seria libcamera (Simple/
  SoftISP) ou um app que leia RAW Bayer via V4L2 e faça demosaic/AGC no CPU/GPU.

## Ordem sugerida

1. Extrair endereços I2C e sequências de init dos blobs de câmera do vendor
   (repositório TheMuppets ou partição `vendor` de outro aparelho cebu).
2. DTS: adicionar `regulator-fixed` dos 5 trilhos + pinmux MCLK/reset e nós
   `ov64b@..`/`ov16a1q@..`/`ov02b10@..`/`ov02b1b@..` nos barramentos CCI
   (master 0 e 1) com endpoints para `csiphy0/1/2`.
3. Portar/validar primeiro o driver do **OV16A1Q** ou **OV64B** (driver menor,
   modo 1920×1080/1280×720 RAW10) e testar `media-ctl`/`v4l2-ctl --stream-mmap`
   no `/dev/video*` correspondente.
4. Integrar libcamera/Megapixels e calibrar exposição/ganho; depois os dois
   sensores de 2 MP.
5. Opcional: testar Venus (`venus.mbn`) para decode de vídeo e o boost do flash
   do PMI632 (`schgm-flash@a600` / `FLASH_ACTIVE`).

Nada desta lista além do CAMSS/CCI foi feito ainda; o bloqueio real são os
drivers/tabelas de init dos sensores, não o controlador.
