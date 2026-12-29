# Crash intermitente do modem/MPSS (`User-PD grace timer expired for wlan_process`)

Estado em 29/12/2026 — investigação, testes controlados e correção.

## Sintoma

Em cerca de 4 de 5 boots com o firmware WLAN vendor (`WLAN.HL.3.2.4-00782`),
o log do kernel mostrava ~48 s após o boot:

```
qcom_q6v5_pas 6080000.remoteproc: fatal error received: dog_virtual_root.c:92:User-PD grace timer expired for wlan_process (ASID: 1)
remoteproc remoteproc0: crash detected in modem: type fatal error
```

O `remoteproc0` (`6080000.remoteproc`, MPSS) reiniciava; em alguns boots o
Wi‑Fi caía e o desligamento/reinício normal travava em “Will now restart.”.
O contorno de recuperação é o reset por long press (~12 s) no PON
(patches 0025/0026).

## Causa (mecanismo)

- O `modem.mbn` vendor (`MPSS.HA.1.0.c7-00011-KAMORTA_GEN_PACK-1_20210420`)
  tem um **root PD** e um **user PD** `wlan_process` (ASID 1), que executa o
  `wlanmdsp.mbn`. O `wlanmdsp.mbn` não é baixado pelo `ath10k` no AP: o
  `tqftpserv` o entrega ao MPSS quando o modem pede (no log com `-d`:
  `read request for /readonly/vendor/firmware_mnt/image/wlanmdsp.mbn` →
  `/lib/firmware/qcom/sm6115/Motorola/cebu/wlanmdsp.mbn`, com envio dos
  blocos de dados).
- Ao subir o user PD, o root PD arma um **grace timer de ~40 s**. Se o
  `wlan_process` não registrar o virtual dog/heartbeat no root PD a tempo, o
  `dog_virtual_root.c` grava a mensagem acima no SMEM de crash reason; o
  `qcom_q6v5_pas` recebe o IRQ fatal e o remoteproc reinicia o MPSS inteiro.
- No cebu, o `remote processor modem is now up` ocorre por volta de **7,1 s**
  e o fatal em **48,3 s** → Δ ≈ **41,2 s**, compatível com o timer de ~40,3 s
  observado em logs públicos (SDM845/Freebox/Poco F1) e com a análise do
  firmware.
- O handshake do host (`HOST_CAP`, `MSA_READY`, `firmware-5.bin`,
  `board-2.bin`) está OK no cebu: o `wlan0` sobe e associa em 5 GHz; a região
  MSA (`0x51900000`) e o `qcom,msa-fixed-perm` são os do vendor; o PD mapper
  do kernel tem o mapa `mpss_wlan_pd`.

## Testes controlados (todos por `sync; echo b > /proc/sysrq-trigger`, logs em `/home/devuan/modem-test.log`)

| Teste | Configuração | Boots | Resultado |
|---|---|---|---|
| Baseline | vendor HL.3.2.4, ModemManager ativo, sem arquivos extras, settle 0,5 s | 5 | **4 crashes** (~48,3 s) |
| Firmware qcm2290 | `wlanmdsp.mbn` HL.3.3.7 do Debian | 3+ | crash em 48/89/131 s, sem `wlan0` → revertido |
| Controle negativo | `wlanmdsp.mbn` HL.2.0 do Debian | 3 | **3 crashes** em ~48,3 s, `wlan0` ausente → revertido |
| ModemManager desligado | vendor HL.3.2.4, sem arquivos extras, settle 0,5 s, `ModemManager` parado | 4 | 1 crash + **3 boots limpos** (compatível com acaso: 0,8³ ≈ 51%) |
| H1+H2 | vendor HL.3.2.4, **ModemManager ativo**, arquivos de `modem_b/image` copiados, `settle 3 s` | 5 | **5 boots limpos** (0 crashes) |
| D1 (isolamento) | vendor HL.3.2.4, **ModemManager ativo**, **sem** os arquivos extras (180 arquivos de `modem_b` movidos para backup), `settle 3 s`, `tqftpserv -d` | 5 | **5 boots limpos** (`MPSS_UP` 7,15–7,46 s; `wlan0` associado em 5/5; 0 crashes) |
| Validação final | init definitivo do `devuan-mobile-msm` (sem `-d`), sem arquivos extras, ModemManager ativo, `sleep 3` + `/var/lib/tqftpserv/datablock` | 10 | **10 boots limpos** (`MPSS_UP` 7,19–7,35 s; `wlan0`/SSID Omenas em 10/10; 0 crashes; log em `docs/evidence/phone-status-2026-12-29-apps-ui-ai-modem.txt`) |

Conclusões parciais:

- O firmware HL.2.0 piora de forma determinística (3/3 crash, sem `wlan0`):
  o pareamento `wlanmdsp` ↔ `modem.mbn` importa. O vendor HL.3.2.4 é o único
  que mantém `wlan0` funcional.
- Desligar o `ModemManager` não é a correção: com ele **ativo** o teste H1+H2
  ficou 5/5 limpo e o D1 5/5 limpo.
- Os 180 arquivos de `modem_b/image` copiados no H1+H2 **não são
  necessários**: no D1 eles foram removidos e o resultado continuou 5/5 sem
  crash. O `qdsp6m.qdb` não foi pedido pelo modem em nenhum dos boots D1
  (`grep qdsp6m /var/log/tqftpserv.log` = 0 linhas); os pedidos de
  `wlanmdsp.mbn` foram atendidos em todos os boots (`read request for
  /readonly/vendor/firmware_mnt/image/wlanmdsp.mbn`, com envio de blocos).
- O que restou do H1+H2 no D1 e no init definitivo: a espera de **3 s** antes
  de `start_rproc adsp/cdsp/modem` (era 0,5 s) e o diretório
  `/var/lib/tqftpserv/datablock` (além do `/var/lib/tqftpserv` usado para
  `mcfg.tmp`). O `tqftpserv` ainda rejeita arquivos que o modem pede e não
  existem no `modem_b` (`/readonly/firmware/image/modem_pr/mcfg/configs/mcfg_hw/mbn_hw.dig`
  e `mcfg_sw/mbn_sw.dig`) e o `rmtfs` roda somente leitura (`-r`), rejeitando
  `/readwrite/{shob.bin,dhob.bin,ticf.bin,datablock/id_00,datablock/slid_00,mot_rfs/imei_sv}`
  — as mesmas 14 rejeições antes e depois; elas não impedem o `wlan0` nem
  causam o crash.

## Correção

Em `extra/motorola-cebu/etc/init.d/devuan-mobile-msm` (overlay, sem rebuild de
kernel):

1. antes de iniciar `rmtfs`/`tqftpserv`, cria `/var/lib/tqftpserv/datablock`
   com modo 700 (o `tqftpserv` usa `/var/lib/tqftpserv` para `mcfg.tmp`);
2. troca a espera de `0,5 s` por **`sleep 3`** depois de subir
   `rmtfs`/`tqftpserv` e antes de `start_rproc adsp/cdsp/modem`, deixando o
   QRTR/GLINK/TFTP assentar antes do bring-up do MPSS.

**Ressalva de rigor:** o teste D1 ainda manteve juntos o `sleep 3` e o
diretório `/var/lib/tqftpserv/datablock`; não foi medido separadamente qual
dos dois (ou ambos) tirou o crash. Como os dois são baratos e inofensivos, o
init final inclui ambos. Também não foi possível afirmar se o `sleep 3` apenas
muda a janela do timer; a validação estatística (vários boots limpos
consecutivos) é a evidência prática adotada.

O firmware `wlanmdsp.mbn` vendor `WLAN.HL.3.2.4-00782` continua o mesmo (hash
SHA-256 `22a984444182df5eedd4f9925fd049d06ca7f184866beaaf7d3e7fbf75934eda`,
idêntico ao backup vendor); nenhuma partição de firmware foi alterada e o
`ModemManager` ficou **ativo** (não é preciso desabilitá-lo).

**Validação:** 10/10 boots limpos com o init final (sem `tqftpserv -d`) + 5/5
no D1 (que diferia só por logar com `-d`) = **15 boots limpos consecutivos
sem os arquivos extras**; 20/20 incluindo o H1+H2 com extras. Em todos, o
`wlan0` associou em 5 GHz (SSID Omenas) e o `MPSS_UP` ficou entre 7,19 e
7,35 s; o `dmesg` do boot final tem 0 `grace timer expired`. Com a taxa
baseline de ~4/5 crashes (p≈0,8), a chance de 0/15 limpos por puro acaso é
≈3,5% (0/20 ≈1,2%). Log completo em
`docs/evidence/phone-status-2026-12-29-apps-ui-ai-modem.txt`.

## Pendências que não são o crash do Wi‑Fi

- Telefonia/dados móveis: sem SIM, o UIM responde `No card found`; dados
  móveis ainda dependem do IPA do SM6115. `ModemManager` 1.24.0 do rootfs
  continua sem o patch `0001-base-modem-allow-qcom-soc-without-net-port.patch`
  (não afeta Wi‑Fi/BT).
- `tqftpserv`/`rmtfs`: arquivos `mcfg_*` ausentes no `modem_b` e escrita em
  `/readwrite` desabilitada por `-r` (não houve corrupção de partições; a
  gravação não foi testada).

## Reprodução do teste

Script temporário usado no aparelho: `/etc/init.d/zz-modem-test` (removido ao
final), que após ~80 s de boot grava em `/home/devuan/modem-test.log`:

1. `MPSS_UP <t>` a partir de `remote processor modem is now up`;
2. `FATAL <t> delta=<t - último MPSS_UP>` e `CRASHES=<n>`;
3. `fw=` (via `fw_build_id` do `ath10k`), `rproc=` (estado de cada remoteproc),
   `wlan0=`, SSID associado, rejeições do `tqftpserv`.

Para reproduzir um ciclo manual: `sync; echo b > /proc/sysrq-trigger`, esperar
~90 s e ler o log acima. Para o `reboot` normal, preferir o SysRq `b`
(o desligamento normal pode travar se o MPSS já tiver crashado).
