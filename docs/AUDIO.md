# Áudio do Moto G9 Power (cebu) — WCD937x/LPASS (28/12/2026)

Estado: **reprodução e captura funcionando** pelo WCD937x/LPASS com UCM próprio
(`sm4250`):

- **Reprodução** em `hw:0,0` (MultiMedia1 → WCD Playback/RX_CODEC_DMA_RX_0):
  - **Earpiece (ouvido interno)**: `RX0 MUX = AIF1_PB` → `RX_RX0` → `INT0` →
    `HPHL_OUT` → WCD937x `IN1_HPHL` → `RX1` → `RDAC3_MUX = RX1` → `EAR_RDAC` → `EAR`.
  - **Headphones (fone)**: `RX0/RX1 MUX = AIF1_PB` → `INT0/INT1` → `HPHL_OUT/HPHR_OUT`
    → `HPHL/HPHR` (switches do WCD937x).
  - Testado com `aplay` (rc=0, eventos `DATA_WRITE_DONE` a cada 130 ms = período de
    6240 frames @ 48 kHz) e `pw-play` via PipeWire/WirePlumber (rc=0; sink
    "Built-in Audio Earpiece playback").
- **Captura** em `hw:0,2` (MultiMedia3 ← WCD Capture/TX_CODEC_DMA_TX_3):
  - **Mic interno**: WCD937x `AMIC2` → `ADC2` (`ADC2 MUX = INP2`) → `ADC2_OUTPUT`
    → TX macro `TX SWR_INPUT4` → `TX SMIC MUX0 = SWR_MIC4` → `TX DEC0 MUX = SWR_MIC`
    → `TX_AIF1_CAP Mixer DEC0`.
  - **HeadsetMic / segundo mic**: `AMIC1` → `ADC1` → `TX SWR_INPUT0` →
    `TX SMIC MUX0 = SWR_MIC0`.
  - Testado com `arecord` (rc=0, RMS ~1000 em sinal ambiente) e `pw-record`
    (RMS ~590); fonte padrão do WirePlumber "Built-in Audio Internal Microphone".
- **UCM**: `extra/motorola-cebu/usr/share/alsa/ucm2/Qualcomm/sm4250/Moto-G9-Power.conf`
  + `.../Moto-G9-Power/HiFi.conf` + symlinks em `conf.d/sm4250/` (card driver
  `sm4250`, longname "Motorola Moto G9 Power"; o PipeWire achou com
  `alsaucm -c hw:0 list _verbs` → HiFi / Earpiece / Headphones / Mic / HeadsetMic).
- **PipeWire**: `devuan-mobile-session` agora inicia `pipewire`, `wireplumber` e
  `pipewire-pulse` no `XDG_RUNTIME_DIR=/run/devuan-mobile`.

- **Alto-falante principal**: smart PA **Awinic AW88258 (ID 0x1852)** em I2C1@0x34
  com reset no GPIO 97, tocando pelo **MI2S primário** (PRI_MI2S_RX → lpi_i2s1 +
  pads egpio 98..101). Driver `aw882xx-cebu.c` (patch 0013, adaptado do driver
  do Moto G10 de Michael McAllister): carrega `aw882xx_spk_reg.bin` (tabela de
  registradores do estoque do cebu, 144 B, CRC32 0x7b0f9fcb — idêntica à do Moto
  G10), programa o trim dos eFuses, limita o ganho a -18 dB e monitora
  temperatura/tensão. Testado: `loaded`, `speaker stream started, status=0x311,
  attenuation=18 dB` com `Speaker Playback Volume=12` e `aplay` rc=0. O UCM tem o
  device "Speaker" (prioridade 150; controle `PRI_MI2S_RX Audio Mixer MultiMedia1`).
- **UCM/PipeWire no rootfs final**: o overlay `extra/motorola-cebu` já leva o UCM
  e `usr/lib/firmware/aw882xx_spk_reg.bin`; falta gerar a imagem nova e testar a
  instalação limpa.

Ainda **falta**:

- **Áudio de chamada** (`VoiceMMode1` / Q6Voice): depende de SIM/ModemManager e de
  rotas específicas de voz (o `callaudiod` já está instalado).
- Testar fisicamente fone/headset e o alto-falante (o amp reporta I2S ok, mas a
  confirmação audível depende do aparelho).
- Evitar que o `alsa-utils` restaure um `asound.state` antigo no boot (os
  controles agora devem ser só do UCM; adicionar `update-rc.d alsa-utils disable`
  no `build-rootfs.sh`).

## Patches de kernel envolvidos

- `0009-arm64-dts-qcom-cebu-add-WCD937x-LPASS-audio-bring-up.patch`: nós LPASS RX/TX/VA,
  `swr1` (RX) e `swr0` (VA_TX) com `qcom,clock-stop-not-supported;`, codec WCD937x,
  slaves SoundWire e card `qcom,qrb4210-rb2-sndcard` (variante sm4250).
- `0010-soundwire-qcom-reinit-link-on-resume-without-clock-stop.patch`: decide
  suporte a clock stop no `runtime_suspend` (todos os slaves) e aceita
  `qcom,clock-stop-not-supported` no nó do mestre; sem isso o link VA/TX não volta
  do runtime suspend (`write overflow` no FIFO de comandos) e o resume do codec
  falha com `ASoC error (-61)`.
- `0011-soundwire-qcom-skip-ports-without-word-length.patch`: não programar portas
  cujo `qcom,ports-word-length` é `0xff` (no swr0 os port params ficam com `num=0`
  e disparavam WARN em `qcom_swrm_port_target` na captura).
- `0012-arm64-dts-qcom-cebu-add-mi2s-speaker-link-and-aw88258-amp.patch`: pinctrl do
  MI2S primário (`lpi_i2s1` + `egpio` gpio98..101), nó do amp em `i2c1@0x34`
  (`motorola,cebu-aw882xx`, reset GPIO 97), `dai@10` do `q6afedai` para
  `PRIMARY_MI2S_RX` e link "Speaker".
- `0013-ASoC-codecs-add-cebu-aw88258-speaker-amplifier.patch`: driver
  `sound/soc/codecs/aw882xx-cebu.c` (config `SND_SOC_AW882XX_CEBU=y`).
- `devuan-mobile-audio-probe.sh`: re-probe tardio do `a730000.codec` (corrida do
  voto de clock do q6afe `0x100f4` nos primeiros segundos do ADSP; o `0009` já tem
  `assigned-clocks` para RX 22.5792 MHz e TX/VA 19.2 MHz e `qcom,dmic-sample-rate =
  600000` no `vamacro`).

## Por que o re-probe é necessário (corrida do voto de clock)

O `va_macro` é sondado ~3 s depois do ADSP subir. Nesse momento o ADSP responde
`cmd = 0x100f4 returned error = 0x16` ao voto de clock do `q6afe`; com o ADSP já
assentado, forçar o re-probe de `a730000.codec` faz `va_macro`, `rx/tx_macro`, os
dois SoundWire, o codec e o `sound` card subirem em cascata. Log esperado:
`audio-probe: placa de som pronta (tentativa 1, uptime 20s)`.

## Diagnóstico (resolvido nesta sessão)

- **Sintoma**: `aplay -D hw:0,0` dava `write error: Input/output error` em ~0,5 s;
  no kernel apenas `swrm_wait_for_wr_fifo_avail err write overflow`/`ASoC error
  (-61)` e, depois do patch 0010, o trigger START funcionava mas não chegavam
  eventos `DATA_WRITE_DONE` (o ADSP só drenava os buffers no EOS/STOP).
- **Causa**: não era o SoundWire em si (os barramentos já estavam ativos); o
  DAPM do card ficava todo `Off` porque os muxes do RX macro não estavam
  configurados (`RX_MACRO RX0 MUX` em `ZERO`, `RX INT0_1 MIX1 INP0` em `ZERO`,
  `RX INT0 DEM MUX` em `NORMAL_DSM_OUT`). Sem caminho DAPM completo, o RX macro
  não era alimentado e o DMA do LPASS não consumia o stream.
- **Correção**: UCM com as sequências acima; a captura também precisou do
  `MultiMedia3 Mixer TX_CODEC_DMA_TX_3 = 1` no verb e das rotas do tx_macro
  (`TX DEC0 MUX = SWR_MIC`, `TX SMIC MUX0 = SWR_MIC0/SWR_MIC4`,
  `TX_AIF1_CAP Mixer DEC0 = 1`).
- Avisos inofensivos que restam: `din-ports (3) mismatch with controller (4)` no
  swr0 e `din-ports (0)/(5)` no swr1 (o DT segue o agatti upstream; só a portas
  usadas são configuradas) e `wcd937x_codec: clk already disabled` ao desmontar
  headphone (contador de clock do RX no driver do codec).

## Próximos passos

1. Confirmar fisicamente a saída no ouvido, no alto-falante (volume mínimo
   seguro: `Speaker Playback Volume` = 12, equivalente a -18 dB) e em um headset
   com fone/mic (detecção de jack = input "Headset Jack", `JackControl
   "Headphone Jack"` / `"Mic Jack"` no UCM).
2. Áudio de voz (`VoiceMMode1`) quando houver SIM: rotas de voz no q6routing/UCM
   e `callaudiod` (já instalado).
3. Opcional: ajustar os UCMs para o gain de cada saída (o amp já controla o
   volume por `Speaker Playback Volume`) e limpar o aviso de portas
   (`qcom,din-ports`) do swr0/swr1.
