# Áudio do Moto G9 Power (cebu) — bring-up WCD937x/LPASS (28/12/2026)

Estado: **placa de som registrada automaticamente no boot** (`card0 [Motorola Moto G9
Power]: sm4250`, PCMs MultiMedia1..3 + VoiceMMode1, jack de headset detectado). Ainda
**não sai som**: a reprodução falha no resume do codec WCD937x por erro de escrita no
barramento SoundWire VA (`swrm_wait_for_wr_fifo_avail err write overflow`). Veja abaixo
o que foi feito e o que falta.

## O que foi adicionado

- Patch de kernel `0009-arm64-dts-qcom-cebu-add-WCD937x-LPASS-audio-bring-up.patch`:
  - label `apr: apr` em `sm6115.dtsi`;
  - nós LPASS copiados de `agatti.dtsi` (que já usa os compatíveis `qcom,sm6115-lpass-*`):
    `rxmacro@a600000`, `txmacro@a620000`, `vamacro@a730000`, `lpasscc@a7e0000`,
    `lpass_audiocc@a6a9000`, `swr1@a610000` (RX) e `swr0@a740000` (VA TX);
  - pinctrl `lpass_rx_swr_active`/`lpass_tx_swr_active` no `lpass_tlmm`
    (gpio0-2 = TX SWR, gpio3-5 = RX SWR) aplicado em `rxmacro`/`txmacro`;
  - `swr0` com `clocks = <&vamacro>` (o `fsgen` do VA macro habilita o SWR_CLK do VA;
    com `<&txmacro>` o link falhava com "link failed to connect");
  - serviços Q6Voice no APR (`q6mvm@9`, `q6cvs@a`, `q6cvp@b` + `q6voicedai`), como no
    Motorola dubai (sm7325);
  - codec `wcd9375` (compatíveis `qcom,wcd9375-codec`, `qcom,wcd9370-codec`) com reset
    GPIO 92 (pinctrl active/sleep), supplies L9A (rxtx/px/io) e L14A (buck),
    micbias 1/2/3/4 = 1.8/2.6/1.8/1.8 V, MBHC thresholds do downstream;
  - slaves SoundWire `codec@0,4` (RX) em `swr1` e `codec@0,3` (TX) em `swr0`
    (`sdw20217010a00`, mapas de porta/canal do WCD937x);
  - nó `sound` compatible `qcom,qrb4210-rb2-sndcard` (driver `sm8250.c`, variante sm4250)
    com links MultiMedia1..3, VoiceMMode1, WCD Playback (`RX_CODEC_DMA_RX_0`) e
    WCD Capture (`TX_CODEC_DMA_TX_3`).
- Configs embutidos (`boards/kernel-configs/cebu.fragment`): `SM_LPASSCC_6115=y`,
  `SND_SOC_LPASS_{RX,TX,VA}_MACRO=y`, `SND_SOC_LPASS_MACRO_COMMON=y`,
  `SND_SOC_QDSP6_Q6VOICE=y` (o resto do bloco de áudio já estava `=y`).
- `extra/motorola-cebu/usr/local/bin/devuan-mobile-audio-probe.sh`, chamado em segundo
  plano pelo `/etc/init.d/devuan-mobile-msm`: espera 8 s e força
  `echo a730000.codec > /sys/bus/platform/drivers_probe` até a placa aparecer.

## Por que o re-probe é necessário (corrida do voto de clock)

O `va_macro` é sondado ~3 s depois do ADSP subir. Nesse momento o ADSP responde
`cmd = 0x100f4 returned error = 0x16` ao voto de clock (`AFE_CMD_REMOTE_LPASS_CORE_HW_VOTE_REQUEST`
do `q6afe`), o callback do `q6afe` não trata resposta de erro para esse comando, o waiter
não é acordado e o probe falha com `-110` (`AFE failed to vote (4)`). Com o ADSP já
assentado, forçar o re-probe de `a730000.codec` faz `va_macro`, `rx/tx_macro`, os dois
SoundWire, o codec e o `sound` card subirem em cascata (é o mesmo workaround descrito no
commit do ROCKNIX "build SM8250 audio as modules to fix silent boot" e no patch LKML
"q6afe: fix clk vote response type mismatch"). Log esperado no boot:
`audio-probe: placa de som pronta (tentativa 1, uptime 20s)`.

## Diagnóstico atual

- `dmesg`: `wcd937x_codec audio-codec: bound sdw:2:0:0217:010a:00:4` e `...00:3`;
  `input: Motorola Moto G9 Power Headset Jack as .../card0/input2`; card0 registrada.
- Aviso inofensivo: `supply vdd-mic-bias not found, using dummy regulator` (o
  downstream não define essa supply; o driver bulk-get recebe regulador dummy).
- Avisos de portas: `din-ports (0)/(5) mismatch with controller (1)/(6)` no RX e
  `din-ports (3) mismatch with controller (4)` no VA — o driver usa os valores do DT,
  mas vale ajustar depois.
- **Bloqueio atual**: ao abrir `hw:0,0` (`aplay`), o `wcd937x_codec` tenta o runtime
  resume/regcache sync pelo slave TX (regmap do WCD937x fica no escravo TX) e o barramento
  `a740000.soundwire` acusa `swrm_wait_for_wr_fifo_avail err write overflow` →
  `ASoC error (-61)` em `snd_soc_pcm_component_pm_runtime_get()`. Também aparece
  `qcom_swrm_irq_handler: SWR bus clsh detected` no probe do VA.
- O amplificador de alto-falante do cebu é um **AW882xx smartpa em I2C1@0x34**
  (reset gpio97, irq gpio112, MI2S primário; `awinic,aw882xx_smartpa` no downstream),
  sem driver mainline equivalente habilitado (o mainline tem `aw88261`, usado no
  Motorola dubai, mas com firmware ACF próprio). Sem ele, o alto-falante não toca;
  fone/ouvido/mic passam pelo WCD937x.

## Atualizações de 28/12 (tarde, via SSH Wi-Fi)

- `assigned-clocks`/`assigned-clock-rates` adicionados aos macros (RX 22.5792 MHz,
  TX/VA 19.2 MHz) e `qcom,dmic-sample-rate = <600000>` no `vamacro` (valor do downstream
  do cebu; o `txmacro` não lê essa propriedade). Com isso a placa sobe já no probe
  (~7–10 s) ou no re-probe do script (~15 s), sem o "AFE failed to vote" bloquear.
- Testado `swr0@a740000` com `clocks = <&txmacro>` (como no `agatti.dtsi` upstream):
  o resume falha com `swrm_wait_for_frame_gen_enabled: link status not disconnected` /
  `link failed to connect`. O clock correto para o barramento VA é o `fsgen` do
  `vamacro` (`clocks = <&vamacro>`): o frame generator liga.
- Mesmo com `vamacro`, abrir `hw:0,0` falha no resume do codec com
  `swrm_wait_for_wr_fifo_avail err write overflow` em `a740000` (sem "bus clash" no
  boot atual) → `ASoC error (-61)` em `wcd937x_codec`. O `wcd937x` usa o escravo TX
  (`swr0`) como regmap (CSR), então o barramento VA precisa drenar o FIFO de comandos
  para qualquer reprodução/captura funcionar.
- Pistas: ROCKNIX/`aupad` (SM6225, mesmo bloco LPASS) usa `swr1` TX "under the VA macro",
  `assigned-clock-rates` iguais e observa que o voto `LPASS_HW_DCODEC_VOTE` é o único
  aceito; o `wcd937x-sdw.c` tem bug de overflow do `tx-channel-mapping` (12 valores em
  tabela de 11) corrigido com `min_t` no nosso tree. Verificar `wr_fifo_depth` lido de
  `SWRM_COMP_PARAMS` no master VA (se 0, o loop acusa overflow imediatamente), a ordem
  de resume `vamacro`/`swr0` e o reset `lpasscc 0`. Debugfs soundwire já disponível em
  `/sys/kernel/debug/soundwire/` (montar debugfs).

## Próximos passos

1. Investigar o write overflow do SoundWire VA (`a740000`): conferir `wr_fifo_depth`,
   a ordem de runtime resume (`vamacro` → `swr0`), o reset `lpasscc 0` e a configuração
   de portas; comparar com o que o ROCKNIX/Nova-Deck usam no SM8250/SM6225.
2. Com o codec respondendo, testar tom em `hw:0,0` com os switches do mixer
   (`RX_CODEC_DMA_RX_0 Audio Mixer MultiMedia1`, `RX_RX0 Digital Volume`,
   `EAR_RDAC Switch`/`EAR_PA Volume` ou `HPHL/HPHR` + `*_RDAC Switch`).
3. Portar/habilitar o amplificador AW882xx (ou testar `aw88261` + ACF) e o caminho MI2S
   primário para o alto-falante.
4. Criar UCM (`alsa-ucm-conf` específico do cebu) para PipeWire/Phosh: rotas de
   alto-falante, fone, ouvido, mic e chamadas; `callaudiod`/`wys` já estão instalados.
5. Áudio de voz (VoiceMMode1) depende também de SIM/ModemManager (ver `docs/STATUS.md`).
