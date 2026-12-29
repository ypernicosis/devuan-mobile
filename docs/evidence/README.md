# Evidências — Moto G9 Power (`cebu`, XT2091-4)

Coletadas no **aparelho físico** conectado por USB. Há dois conjuntos:

## 1. Linux-only com boot direto pelo ABL (28/12/2026)

Android removido do armazenamento interno; o celular inicia pelo ABL da Motorola no kernel
mainline (7.4.0-rc6-next + patches DSBJ), com rootfs Devuan 6 Excalibur + Phosh 0.46 em
`userdata`, display/backlight/touch/GPU funcionando e acesso por USB ACM+ECM/SSH.

| Arquivo | O que prova |
|---|---|
| `phone-phosh-live.png` | **Phosh na tela real do painel** (720×1640): lock screen com relógio, data, ícone de bateria e “Slide up to unlock”, capturado no próprio aparelho com `grim` no Wayland (`WAYLAND_DISPLAY=wayland-0`, sessão `devuan-mobile-phosh` com GPU Adreno 610, sem `WLR_RENDERER=pixman`) |
| `phone-abl-boot-dmesg.log` | `dmesg` completo do boot pelo ABL: `simpledrm`/fbcon inicial, LCDB, `msm_dpu ... bound 5e94000.dsi`, `Initialized msm`, `fb0: msmdrmfb`, backlight `aw99703`, touch `focaltech-ft8006s-ts` baixando firmware (131.072 B → 52.028 B PRAM, chip id 0x86) e registrando `fts_ts`, `mmc0: new HS200 MMC card`, ext4 `mmcblk0p77` montado em `/newroot`, `switch_root`; GPU `a630_sqe.fw` carregado e **sem** `adreno_load_gpu ... failed` (zap `a610_zap.mbn` presente) |
| `phone-linux-only-gpt.txt` | Atributos GPT após o boot: `boot_a` inativo (prio 2, active 0, succ 0) e `boot_b` ativo e *successful* (prio 3, active 1, retry 7, succ 1, unboot 0) — o ABL não decrementa mais o retry |
| `phone-battery-charging.txt` | Bateria/carga funcionando no mainline: `qcom-qg` (QGauge PMI632) em 52%, 4,00 V, +0,72–0,95 A, `Charging`; `pm8150b-charger` (SMB5) online; UPower/Phosh mostram 52% carregando (~2,9 W, 4,5 h para 100%) |

Complementos fora de `docs/evidence/` (em `build/`, ignorado pelo git):
`build/devuan-mobile-cebu-boot.img` (sha256 `fb1d007b…c4514`), `build/kernel/*`,
`build/backup/parts/{vbmeta_*,misc,boot_a,devinfo,gpt_before_success.tar}` e a imagem
`build/devuan-mobile-cebu-rootfs.sparse.img`.

## 2. Protótipo histórico em chroot no Android (27/12/2026)

Coletado com LineageOS 23.0 / Android 16 `userdebug` (kernel 4.19.325), rootfs Devuan
Mobile em `/data/local/tmp/devuan` (chroot não destrutivo). O Android não está mais
instalado no aparelho; serve como registro do protótipo.

| Arquivo | O que prova |
|---|---|
| `phone-chroot-phosh-headless.png` | Phosh 0.46 em `WLR_BACKENDS=headless` + `pixman` (screenshot 720×1640, sem display físico) |
| `phosh-headless-run.log` | `Phosh ready after 2.69s`, screenshot gerado no aparelho |
| `touch-test.log` | `fts_ts` no kernel Android: `getevent -lp`, `evtest` no chroot e `libinput debug-events` (`TOUCH_DOWN/MOTION/UP`) |
| `device-info.log` | Identidade do aparelho, cmdline do Android (`qcom,mdss_dsi_ft8006s_dsbj_video`), partições A/B, DRM do Android |
| `boot_b-stock-header.txt` | Cabeçalho do `boot_b` stock (v2) e sha256 do dump |

## Limitações das evidências antigas (chroot)

- A UI Phosh rodava headless/pixman; não aparecia no painel físico porque o `msm_drm` do
  kernel Android 4.19 não suporta dumb buffers/KMS e o SurfaceFlinger detinha o DRM master.
- O toque era comprovado em evdev/libinput, mas não dirigia a sessão Phosh no chroot
  (faltava VT). Isso foi superado no boot mainline (evidência do conjunto 1).

## 3. Evidências de 29/12/2026 (painel/PON, modem, apps/UI/IA e limpeza)

| Arquivo | O que prova / observação |
|---|---|
| `phone-status-2026-12-29-terminal-foot.txt` | **Terminal funcional/leve (29/12)**: troca do Black Box (≈134 MB RSS, lento) por foot 1.21 (≈18 MB RSS, Wayland), desktop único "Terminal", config 9pt dpi-aware, dock/grid com foot, boot final com 6 apps, Wi‑Fi/modem ok e auto-suspensão ativa |
| `phone-status-2026-12-29-cleanup.txt` | **Estado pós-limpeza (29/12; anterior à troca Black Box→Foot)**: grid do Phosh com 6 apps essenciais (Black Box, Mobile Settings, Calls, Contatos, Settings, Chats), dock sem Epiphany; sem Firefox/Epiphany/WebKit/PWAs/Google/WhatsApp/IA/llama.cpp/greetd/portal-wlr/GOA; memória (~680–700 MB usados, sem swap), sessão pt‑BR/ABNT2/fuso, Wi‑Fi e modem (0 crashes) funcionando; Flatpak/Flathub sem apps; configurações de leveza aplicadas |
| `phone-status-2026-12-29-panel-pon.txt` | Correção do painel FT8006S (patches 0023/0024) e reset long-press PON (0025/0026): `long-press reset enabled`, prepare/unprepare, sessão automática, autosuspend, Wi‑Fi/BT/sensores |
| `phone-status-2026-12-29-power-apps.txt` | Pós-kernel novo: Type-C/carga, `suspend_stats`, cooling/trips, autosuspend, sensores, Wi‑Fi, BT Media1, GeoClue/GPS, rootfs resize; a seção `== apps` (PWA/Flatpak) é **histórico obsoleto** (removidos em 29/12) |
| `phone-status-2026-12-29-apps-ui-ai-modem.txt` | **Histórico**: seções de PWAs e IA local são de recursos removidos em 29/12 (não existem mais no aparelho/rootfs); as seções de interface pt‑BR/ABNT2/fuso, correção/validação do modem (10/10 boots finais + D1 5/5, rejeições do tqftpserv) e autosuspend continuam válidas. `phone-status-2026-12-29-ai-engines.txt` (comparação llm.asm/llama.blood) nunca foi commitado |

**Recursos removidos em 29/12/2026 (histórico):** a pedido do usuário foram removidos
do overlay/build e do aparelho os PWAs (YouTube, WhatsApp Web, Instagram, Gmail,
Google Maps), `devuan-mobile-webapp`/`devuan-mobile-apps-setup`, IA local
(`devuan-mobile-ai`, llama.cpp/TIE, modelos, `docs/AI.md`, `/swapfile`, zram),
Firefox ESR + mobile-config, Epiphany/WebKitGTK, `gnome-console`, apps de
mídia/PIM/utilitários não essenciais, `squeekboard`, `phosh-tour`, `phosh-antispam` e
`htop`. O `Flatpak` base + remoto Flathub foram mantidos **sem apps** para instalar
sob demanda; `docs/APPS.md` documenta como instalar apps e como religar GPS/X11.
As seções antigas de PWAs/IA nas evidências acima ficam apenas como registro histórico.
