# Créditos e linhagem

## Base do fork

- **devuan/arm-sdk** — <https://github.com/devuan/arm-sdk>, de Ivan J. (`parazyd`) e
  colaboradores, GPL-3.0. Todo o esqueleto `sdk`, `lib/`, `config/`, `boards/`, `extra/`
  vem daí. O `README.arm-sdk.md` original foi preservado no repositório.

## Devuan

- **Devuan 6 Excalibur** — <https://www.devuan.org>. Rootfs arm64 gerado com
  `debootstrap` e os repositórios oficiais (`https://packages.devuan.org/merged`), sem
  systemd (`sysvinit-core`, `eudev`, `elogind`, `seatd`).

## Interface móvel

- **Phosh / Phoc / Phrog / phosh-osk-stub** — <https://phosh.mobi/> (Purism / Phosh team,
  GPL-3.0). Pacotes do repositório Devuan Excalibur (Phosh 0.46).
- **Squeekboard** — teclado virtual alternativo (Purism, GPL-3.0).
- **GNOME** — apps adaptativos (Console, Text Editor, Nautilus, Contatos, Calendário,
  Clima, Mapas, Relógios, Web/Epiphany, Calculadora etc.) e daemons `gsd-*`.
- **NetworkManager**, **BlueZ**, **PipeWire**, **WirePlumber**, **ModemManager**.

## Moto G9 Power (`cebu`) em mainline

- **Val Packett** (`valpackett`) — árvore
  [`valpackett/linux-qclaptops`](https://github.com/valpackett/linux-qclaptops)
  (`uwu-next`) e série LKML `[PATCH 0/6] arm64: dts: qcom: Add Moto G9 Play (guamp) /
  Power (cebu)` (novembro/2026), com DTS e drivers para a variante Tianma (painel Novatek
  NT36525B + touch Novatek SPI).
- **Nura wiki** — <https://wiki.nura.eco/wiki/Motorola_Moto_G9_Power_(motorola-cebu)>:
  status de suporte mainline do aparelho.
- **LineageOS** — base Android 16 (`cebu`) usada para o teste em chroot; kernel
  `4.19.325-cip127-st11-perf` com `msm_drm`.

## Outras referências

- **Movuan** (`l2385/movuan-recipes`, GitLab) — receitas `debos` de Devuan mobile com
  Phosh/Plasma/Sway; referência para lista de pacotes e organização de overlays.
- **postmarketOS / Mobian** — referências de ecossistema mobile Linux.
- **FocalTech FT8006S / `fts_ts`** — driver downstream presente no kernel Android do
  aparelho; base para o futuro port mainline.

## Ferramentas

- Docker (build `linux/arm64`), `debootstrap` (Devuan), APT, `mkbootimg` (AOSP, futuro),
  `grim`, `wlr-randr`, `libinput`, `evtest`, `adb` (Android platform-tools).

## Licença

GPL-3.0, herdada do `devuan/arm-sdk` — veja `LICENSE`.
