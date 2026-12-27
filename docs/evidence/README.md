# Evidências — Moto G9 Power (`cebu`, XT2091-4)

Tudo aqui foi coletado no **aparelho físico** conectado por USB em **27/12/2026**
(LineageOS 23.0 / Android 16 `userdebug`, `adb root`, kernel 4.19.325), rodando o rootfs
Devuan Mobile final (1012 pacotes, `devuan-mobile-cebu-rootfs.tar.gz` sha256
`2c41c5be…c0d1b`). Nada foi gravado em partições do Android: o protótipo vive em
`/data/local/tmp/devuan`.

| Arquivo | O que prova | Como reproduzir |
|---|---|---|
| `phone-chroot-phosh-headless.png` | **Phosh 0.46 rodando no celular**: tela de bloqueio 720×1640 com relógio (18:23), data "Sunday, December 27" e "Slide up to unlock" | `./mobile/scripts/chroot-run-phosh-headless.sh` |
| `phosh-headless-run.log` | Saída do comando acima: `Phosh ready after 2.69s`, screenshot 720×1640 gerado no aparelho | idem |
| `touch-test.log` | **Touchscreen `fts_ts` funcional**: `getevent -lp` (capacidades), `evtest` no chroot (eventos crus `ABS_MT_*`/`BTN_TOUCH`) e `libinput debug-events` (mesma pilha do Phoc) decodificando `TOUCH_DOWN` → `TOUCH_MOTION` → `TOUCH_UP` | `./mobile/scripts/phone-touch-test.sh` |
| `device-info.log` | Identidade do aparelho, build, kernel/cmdline (painel `qcom,mdss_dsi_ft8006s_dsbj_video`), tela 720×1640 @ 280 dpi, partições A/B, DRM (`card0-DSI-1 connected 720x1640x60`, sem `/dev/fb*`), `fts_ts` | comandos `adb shell` listados no próprio arquivo |
| `boot_b-stock-header.txt` | Cabeçalho do `boot_b` stock (header v2, page 4096, kernel/ramdisk/dtb sizes e endereços, os_version 16.0.0 patch 2026-01) + sha256 do dump | `python3 mobile/scripts/bootimg-info.py boot_b-stock.img` |

## Hashes (sha256)

```
9abed62c76b194a18a09bd1184e1a97967cc633ac3552b9c625fdfc0b9d8b215  boot_b-stock-header.txt
c258a501c9bbdd1121bdc3bf957b3b8ed10deb3250174c0e11797a8144b3189d  device-info.log
f55eea428d7d3d6b82259aff77fb915215eb5f7bec34c2c846e2afe3d39aa701  phone-chroot-phosh-headless.png
df67ff0282c0dd8319d474281d78e99617d66876b89f336c6335c123cc46b1cc  phosh-headless-run.log
dc3334b7aebbd2330934161eea7641fb995f58d3a3f00abd92f4e1e703dc5cda  touch-test.log
```

## Limitações que estas evidências NÃO superam

- A UI Phosh foi executada com `WLR_BACKENDS=headless` + `WLR_RENDERER=pixman`; a imagem
  não apareceu na tela física do celular (o `msm_drm` do kernel Android 4.19 não suporta
  dumb buffers/KMS e o `SurfaceFlinger` detém o DRM master).
- O toque foi comprovado no nível do kernel/evdev/libinput; **não** foi possível dirigir a
  sessão Phosh com o toque no chroot porque o backend `libinput` do wlroots exige um VT
  (`/dev/tty0`), inexistente no Android (detalhes em `docs/STATUS.md`).
- O boot direto do Devuan (sem Android) exige o port mainline do painel DSBJ FocalTech
  FT8006S e do touch `fts_ts`; veja `docs/RESEARCH.md`.
