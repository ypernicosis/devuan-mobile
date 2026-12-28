# Drivers e suporte que faltam no Moto G9 Power (cebu) — levantamento 28/12/2026

> **Atualização (mesmo dia, após o levantamento):** os drivers de remoteproc/QRTR/GLINK/
> IPA/PD-mapper, Wi-Fi (`ATH10K_SNOC`), Bluetooth (`BT_QCA`), áudio (SND_SOC/QDSP6/WCD937x/
> WSA/SoundWire), Venus, WDT, Type-C e pinos LPI foram **embutidos (`=y`)** em
> `boards/kernel-configs/cebu.fragment`; os firmwares de `modem_b/image` foram convertidos
> com `pil-squasher` para `/lib/firmware/qcom/sm6115/Motorola/cebu/` (`adsp/cdsp/modem/
> venus/ipa_fws.mbn`), o `wlanmdsp.mbn` + `bdwlan_cebu_ipa.bin` viraram
> `ath10k/WCN3990/hw1.0/board-2.bin` (variante `Motorola_cebu`) e foram instalados
> `wpasupplicant`, `iio-sensor-proxy`, `rmtfs` (master com `-S`) e `tqftpserv`.
> Resultado: **ADSP/CDSP/MPSS sobem, QRTR funciona, Wi-Fi escaneia redes e Bluetooth
> (WCN3950, patch DTS 0008) fica UP RUNNING** — ver `docs/STATUS.md` e `docs/UI.md`.
> Continuam faltando de verdade: **IPA do SM6115** (bloqueia o ModemManager), **áudio**
> (DTS/UCM/amp), **câmera** (CAMSS) e **sensores** (`libssc`/registro). O restante deste
> documento é o levantamento original e deve ser lido com essa ressalva.

Pesquisa feita no kernel em uso (`7.4.0-rc6-next` + patches em `kernel/cebu-dsbj/`),
no `dmesg` do aparelho e nas partições de firmware do próprio celular (`modem_b/image`).
Resumo: **o que falta não é só driver inexistente** — boa parte dos drivers já existe no
mainline, mas está compilada como **módulo (`=m`) e o rootfs não tem `/lib/modules`**
(log `ls: cannot access '/lib/modules': No such file or directory`), então nada disso
carrega. Além disso faltam **firmware** (está em `modem_b/image` em formato dividido
`.mdt` + `.bXX`), **nós de DTS** e **serviços de userspace**.

## 1. Já funciona (nenhum driver faltando)

| Hardware | Driver / observação |
|---|---|
| Painel FT8006S, backlight AW99703, LCDB PMI632 | `msm_drm` + `panel-focaltech-ft8006s` + `aw99703` + `qcom-lcdb-regulator` (embutidos; pequeno aviso de DT `awinic,iled-max-microamp` inválido — usa default do chip) |
| Touch FocalTech FT8006S_AA SPI | `focaltech-ft8006s-ts` (patch 0004, SPI v1.1.1) |
| GPU Adreno 610 | `msm`/`adreno` + `a630_sqe.fw` + `a610_zap.mbn` (squash do `modem_b`) |
| Bateria e carga | `qcom_qg` (patch 0005 + QGauge) e `qcom_smbx` SMB5 (patch 0006); UPower/Phosh 52% carregando |
| USB gadget ACM+ECM, eMMC HS200, RTC, reguladores RPMh/SPMI, ADC5, TSENS | embutidos e ativos |

## 2. Wi-Fi / Bluetooth (WCN3990)

**Drivers existem no mainline, mas estão `=m` (não carregam sem módulos):**
`CONFIG_ATH10K_SNOC=m`, `CONFIG_QCOM_Q6V5_PAS=m`, `CONFIG_QCOM_Q6V5_COMMON=m`,
`CONFIG_QCOM_RPROC_COMMON=m`, `CONFIG_QCOM_SYSMON=m`, `CONFIG_QCOM_PIL_INFO=m`,
`CONFIG_QCOM_IPA=m`, `CONFIG_QCOM_PD_MAPPER=m`, `CONFIG_QRTR=m`, `CONFIG_QRTR_SMD=m`,
`CONFIG_RPMSG_QCOM_GLINK_SMEM=m`, `CONFIG_QCOM_PMIC_GLINK=m`, `CONFIG_BT_QCA=m`,
`CONFIG_BT=m`.

- **Wi-Fi:** o nó `&wifi` (`qcom,wcn3990-wifi`, `qcom,calibration-variant = "Motorola_cebu"`)
  está `status = "okay"` no DTS, mas o driver `ath10k_snoc` não é embutido. Além do
  driver, o WCN3990 depende do **MPSS (modem) rodando** para carregar o firmware
  `wlanmdsp.mbn` (via `tqftpserv`), e dos dados de calibração `bdwlan.*` / `board-2.bin`
  (o `modem_b/image` tem `wlanmdsp.mbn`, `bdwlan.bin`, `bdwlan_cebu_ipa.bin` e dezenas de
  `bdwlan.*`; o rootfs só tem firmware genérico `qcom/qcm2290`, `qrb4210`, `sdm845`, sem a
  variante `Motorola_cebu`). Pode ser necessário adicionar `firmware-name` no nó `&wifi`
  (o driver lê essa propriedade em `ath10k/snoc.c`).
- **Bluetooth:** nó `bluetooth` (`qcom,wcn3990-bt`, UART4/serdev, supplies L9/L16/L17/L23)
  já existe no DTS; `CONFIG_BT_QCA` suporta `wcn3990-bt`, mas está `=m`. Verificar
  `CONFIG_SERIAL_DEV_BUS` e firmware de patch/NVM do WCN3990 (não há arquivos `qca/...`
  no rootfs; o vendor tem `btfm.bin`/`btfw*` na partição de firmware do modem).
- **Userspace faltando:** `wpa_supplicant` ou `iwd` (nenhum instalado; NetworkManager já
  está), `rmtfs`, `tqftpserv`, `pd-mapper` (nenhum instalado).

## 3. Modem / telefonia (MPSS + IPA)

- **Drivers no mainline:** `QCOM_Q6V5_PAS` (compatível `qcom,sm6115-mpss-pas`),
  `QCOM_Q6V5_COMMON`, `QCOM_RPROC_COMMON`, `QCOM_SYSMON`, `QCOM_PIL_INFO`,
  `QCOM_IPA`, `QRTR`, `QRTR_SMD`, `RPMSG_QCOM_GLINK_SMEM` — todos `=m` hoje.
- **DTS:** `&remoteproc_mpss` já está `okay` com
  `firmware-name = "qcom/sm6115/Motorola/cebu/modem.mbn"`. Porém **não existe nó de
  dispositivo IPA** no `sm6115.dtsi` (só as reserved-memory `pil_ipa_fw_mem`/`pil_ipa_gsi_mem`);
  se o modem precisar de IPA (dados/IPA offload) será preciso portar o nó IPA (como no
  SM8250/violet).
- **Firmware:** `modem_b/image` tem `modem.mdt` + 27 `modem.bXX` e `ipa_fws.mdt` + 5
  `ipa_fws.bXX` (além de `modemr.jsn`, `modemuw.jsn`, `qdsp6m.qdb`). O DTS espera um
  arquivo único `modem.mbn` → squash com `pil-squasher` para
  `/lib/firmware/qcom/sm6115/Motorola/cebu/modem.mbn` (e `ipa_fws.mbn` se usar IPA).
- **Userspace faltando:** `rmtfs`, `tqftpserv`, `pd-mapper` (para o MPSS acessar
  modemst1/2/fsg/fsc e serviços QRTR); `ModemManager` já está instalado.

## 4. Áudio (ADSP + WCD937x + SoundWire + amplificador)

- **Drivers no mainline, todos `=m`:** `SND_SOC_QCOM`, `SND_SOC_SM8250`,
  `SND_SOC_QDSP6*` (APR/ADM/ASM/AFE/APM), `SND_SOC_WCD937X`, `SND_SOC_WCD937X_SDW`,
  `SND_SOC_WCD_CLASSH`, `SND_SOC_WSA881X`, `CONFIG_SOUNDWIRE`, `CONFIG_SLIMBUS`,
  `CONFIG_PINCTRL_SM6115_LPASS_LPI`, `CONFIG_QCOM_Q6V5_PAS` (ADSP), `QCOM_PD_MAPPER`,
  `QRTR`, `RPMSG_QCOM_GLINK_SMEM`.
- **O que falta de verdade (porting):**
  1. **DTS de áudio não existe** no mainline para o cebu: não há nó `sound`, nem nós de
     codec WCD937x / SoundWire / amplificador. O downstream (overlay Motorola) usa
     WCD937x + SoundWire/SWR, WSA881x e amplificador `aw882xx_smartpa` em I²C 0x34, além
     de `msm_cdc_pinctrl`/LPI GPIOs. Será preciso escrever esses nós.
  2. **Placa de som:** o driver de máquina mainline `sound/soc/qcom/sm8250.c` só casa
     `qcom,sm8250-sndcard` (não há binding `qcom,bengal-asoc-snd`/SM6115); provavelmente
     dá para usar/estender a máquina SM8250, mas precisa validar compatíveis e DAI links.
  3. **Amplificador:** o mainline tem `aw88261`/`aw88258` (`awinic,aw88261`), não o
     `aw882xx_smartpa` do cebu; verificar compatibilidade de registradores ou portar o
     driver/ajustar compatível.
  4. **Firmware:** squash de `adsp.mdt` + 35 `adsp.bXX` → `qcom/sm6115/Motorola/cebu/adsp.mbn`
     (o DTS já aponta para esse caminho). Também há `adspr.jsn`/`adsps.jsn`/`adspua.jsn`.
  5. **Userspace:** `alsa-ucm-conf`, PipeWire e WirePlumber já instalados; falta perfil
     UCM específico do cebu (rotas de fone/headset/mic/speaker).

## 5. Vídeo (Venus) — opcional, fácil

- Driver `CONFIG_VIDEO_QCOM_VENUS=m` e nó `&venus` já `okay` com
  `firmware-name = "qcom/sm6115/Motorola/cebu/venus.mbn"`. Falta só embutir o driver e
  fazer squash de `venus.mdt` + 12 `venus.bXX` (opcional: decodificação de vídeo por
  hardware).

## 6. Câmera — o maior buraco

- **Não há suporte mainline para a câmera do SM6115:** `drivers/media/platform/qcom/camss`
  só casa `qcom,sdm660-camss`, `qcom,sm8250-camss` etc.; o `sm6115.dtsi` não tem nós
  CAMSS/CCI/CSIPHY e o cebu não tem DTS de câmera.
- **Sensores:** o aparelho usa OV64B (principal), OV02B10/OV02B1B, OV16A1Q e S5K4H7
  (frontais/macro/profundidade, conforme overlay Motorola); não há drivers mainline para
  eles (o config só tem `VIDEO_S5KJN1=m`, outro sensor).
- Conclusão: câmera exige portar CAMSS para SM6115 + DTS + drivers de sensores —
  projeto à parte, o mais trabalhoso.

## 7. Sensores (SSC / Snapdragon Sensor Core) e sensores de movimento

- Não é um driver de barramento no AP: os sensores (acelerômetro/giroscópio/magnético/
  luz etc., no cebu: ICM4x6xx, STK8baxx, VCNL36866, etc.) rodam no **ADSP/SSC** e são
  acessados por QRTR.
- Mainline precisa de: ADSP rodando (`adsp.mbn` + QCOM_Q6V5_PAS/QRTR/PD_MAPPER), biblioteca
  **libssc** (`ssccli`/libssc) no userspace (não instalada) e o **registro de sensores**
  proprietário do vendor (`proprietary/vendor/etc/sensors/sns_reg_config` no repositório
  TheMuppets; não está no rootfs). `iio-sensor-proxy` também não está instalado.
- Não há driver mainline para o barramento SSC/CHRE do sensor core; o caminho é ADSP +
  libssc + registro do vendor (o mesmo bloqueio relatado em outros SM6115/SM6150).

## 8. Drivers pequenos que estão `=m` e deveriam virar `=y` (ou módulos instalados)

| Config | Hoje | Para quê |
|---|---|---|
| `CONFIG_QCOM_WDT` | `=m` | watchdog APSS (reinício em travamento) |
| `CONFIG_QCOM_SPMI_TEMP_ALARM` | `=m` | alarme térmico do PMIC |
| `CONFIG_TYPEC_QCOM_PMIC` / `CONFIG_TYPEC` | `=m` | detecção de papel/orientação USB-C (carregamento/OTG) |
| `CONFIG_QCOM_PMIC_GLINK` | `=m` | bateria via GLINK (alternativa ao QGauge; não usada no cebu) |
| `CONFIG_QCOM_Q6V5_MSS` | `=m` | remoteproc MSS (não usado se usar PAS para MPSS) |
| `CONFIG_VIDEO_QCOM_VENUS` | `=m` | codec de vídeo |
| `CONFIG_PINCTRL_SM6115_LPASS_LPI` | `=m` | pinos LPI do áudio |

## 9. Prioridades sugeridas

1. **Stack de remoteproc/QRTR/GLINK/PD-mapper + firmware squash (`modem.mbn`, `adsp.mbn`,
   `cdsp.mbn`) + `rmtfs`/`tqftpserv`/`pd-mapper` + MPSS` → destrava modem, Wi-Fi e a base
   para áudio/sensores.
2. **Wi-Fi/Bluetooth:** embutir `ATH10K_SNOC`, `BT_QCA`, `SERIAL_DEV_BUS`; empacotar
   `wlanmdsp.mbn`/`bdwlan.*` (`board-2.bin` com variante `Motorola_cebu`); instalar
   `wpa_supplicant`/`iwd`.
3. **Áudio:** DTS WCD937x/SWR/amp + máquina de som + driver do amp + UCM.
4. **Sensores:** libssc + `sns_reg_config` + iio-sensor-proxy.
5. **Câmera:** port CAMSS SM6115 + sensores (maior esforço).
6. **Miudezas:** `QCOM_WDT=y`, `QCOM_SPMI_TEMP_ALARM=y`, `TYPEC_QCOM_PMIC=y`; corrigir
   `awinic,iled-max-microamp` no DTS do backlight; opcional `venus.mbn`.
