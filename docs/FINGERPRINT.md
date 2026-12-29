# Impressão digital FPC1020 do Moto G9 Power (cebu) — estado e mapa

Estado em 29/12/2026: **não funcional / não iniciado**. O sensor existe no
aparelho (traseiro, atrás do logo Motorola), mas não há driver mainline nem
suporte no libfprint do Debian. Este documento registra o que foi levantado
para a próxima etapa.

## Hardware (DT downstream do cebu)

O arquivo `bengal-guam-fps.dtsi` (incluído por `bengal-cebu-common-overlay.dtsi`)
define dois nós que coexistem no Android (o HAL escolhe um conforme o lote):

- `fpc_fpc1020` — `compatible = "fpc,fpc1020"`;
  `irq = <&tlmm 65>` (IRQ), `rst = <&tlmm 104>` (reset);
- `fpsensor_fp` — `compatible = "qcom,fingerprint-gpio"`:
  `fp-gpio-power = <&tlmm 106>` (enable de LDO 1,8 V),
  `fp-gpio-int = <&tlmm 65>`, `fp-gpio-reset = <&tlmm 104>`;
  pinctrl ativo também sobe `gpio34` (`ldo3_en_active`, output-high) — ou
  seja, **há dois enables de alimentação**: GPIO34 (3,0 V) e GPIO106 (1,8 V).

O driver downstream da Motorola (`fpc_fpc1020` / `fpc1020_tee.c`) é um
**platform driver que só controla alimentação, reset, IRQ e sysfs**; ele
**não faz transferências SPI**: no Android o barramento SPI do sensor é
acessado pelo **TEE (QSEE)**, e o DT não declara o barramento SPI do FPC (o
mesmo padrão do Xiaomi Mi Note 2 descrito no blog de Yassine Oudjana).

Pistas sobre o SPI:

- No SM6115 os grupos QUP disponíveis são: QUP0 (gpio0-3, touch SPI0),
  QUP1 (gpio4,5,69,70 — I2C1 do backlight/amp), QUP2 (gpio6,7,71,80 — gpio80
  é `CAM_DVDD_SEL` da câmera), QUP3 (gpio8-11 — UART do Bluetooth),
  QUP4 (gpio12,13,96,97 — gpio97 é reset do smart PA), **QUP5 (gpio14-17)**.
- **QUP5 (gpio14-17) é o único grupo QUP livre** e é o candidato mais provável
  para o SPI do FPC1020 (o `qupv3_se5_spi` existe em `spi@4a94000` no DT base
  do SoC, mas não é habilitado em nenhum fragmento do DTBO stock — o TEE o
  controla por fora). A pinagem exata (MOSI/MISO/CLK/CS entre gpio14..17)
  precisa ser confirmada em esquema elétrico ou testada por bit-bang.
- Atenção: habilitar o controlador **QUP5 em modo SPI** pode travar o aparelho
  se o TEE tiver protegido o mestre QUP (relato igual no Mi Note 2). O caminho
  mais seguro é `spi-gpio` (bit-bang) nos GPIOs 14-17, como no artigo.

## O que existe de software

- Driver kernel FPC1020 (série FPC1020/FPC1140/FPC1022 etc.) para mainline,
  feito por Yassine Oudjana (msm8996-mainline, branch
  `msm8996-staging-fpc1020`, `drivers/input/misc/fpc1020.c`) — lê o HWID via
  SPI e chegou a capturar imagem no Mi Note 2. Em 2024 houve também um
  subsistema de fingerprint + integração com libfprint (apresentado em
  contra.com/p/ksPsekMR), mas não está no mainline nem no Debian.
- libfprint do Debian **não tem driver para FPC1020 SPI em ARM** (só FPC MOC
  USB e sensores SPI ACPI ELAN/Goodix). Seria necessário driver kernel +
  driver libfprint (ou solução userspace própria) + `fprintd` + integração
  com o Phosh (que usa o `fprintd`).

## Próximos passos sugeridos

1. Confirmar pinagem do SPI do FPC1020 (esquema do cebu ou teste controlado
   com `spi-gpio` em gpio14-17 + alimentação GPIO34/106 + reset GPIO104 +
   IRQ GPIO65; começar por ler o registro HWID com o driver de referência).
2. Kernel: DTS com pinctrl de alimentação/reset/IRQ, reguladores fixos para
   GPIO34/106 e nó `spi-gpio` + driver `fpc1020` (trazer/portar o driver
   msm8996 e adaptar ao DT do cebu). Validar HWID (`FPC1xxx`) e IRQ.
3. Captura de imagem e correspondência biométrica: portar o driver libfprint
   (2024) ou implementar driver userspace em cima de `spidev`/`/dev/fpc1020`.
4. Integrar com `fprintd` e Phosh (desbloqueio/autenticação); no aparelho
   único, cuidar de segurança (não usar como único fator sem PIN).

Nada disso foi implementado ainda; o que existe no rootfs é apenas a
documentação e o mapa de GPIOs/barramento acima.
