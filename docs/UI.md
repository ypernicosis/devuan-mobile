# Interface (Phosh enxuto), idioma, teclado e fuso — decisões (28–29/12/2026)

Pesquisa feita para sofisticar o Devuan Mobile (Devuan Excalibur + kernel mainline no
Moto G9 Power `cebu`) com foco em: **interface leve**, **idioma pt‑BR/ABNT2/fuso** e
**compatibilidade para instalar apps sob demanda**. Em 29/12/2026, a pedido do
usuário, o rootfs foi reduzido ao essencial: sem navegador, PWAs, apps de
terceiros ou IA pré-instalados (ver seção 2.0 e `docs/APPS.md`).

## 1. O que os projetos de Linux móvel estão fazendo

| Projeto | Base | Shell/UI | Apps | Lições para nós |
|---|---|---|---|---|
| **Nura (ex-postmarketOS)** | Alpine (musl, OpenRC) | Phosh, GNOME Mobile, Plasma Mobile e Sxmo | Catálogo curado de apps GTK4/libadwaita e Kirigami | Sxmo é o mais leve; o wiki de apps GNOME classifica cada app como "mobile" ou "desktop" e indica substituto móvel |
| **Mobian** | Debian puro (systemd) | Phosh (padrão), Plasma Mobile, Sxmo | Calls, Chatty, Portfolio, Megapixels, Firefox + mobile-config, tweaks de escala | É a referência mais próxima de "Debian no celular": curadoria de apps + tweaks de sessão, sem trocar a base |
| **Maemo Leste 2026 "Excalibur"** | **Devuan Excalibur** (mesma base que a nossa!) | Hildon (GTK, leve, estilo Maemo/N900) | sphone (discador), Conversations (Telepathy/XMPP/Matrix), modest, câmera, galeria, NOMWeather, cloudgps, gerenciador de apps | Prova que dá para ter UI móvel nativa leve sobre Devuan Excalibur; porém os pacotes estão no repo próprio do Maemo Leste e a telefonia usa oFono/Telepathy (conflita com nosso ModemManager) |
| **UBports / Lomiri** | Ubuntu Touch | Lomiri (Qt/QML + Mir) | Suíte móvel completa (Dialer, Messaging, Contacts, Camera, Gallery, System Settings, Terminal, Weather, Music, …) — **todos empacotados no Debian 13** | Visual mais "celular" e suíte nativa rica, mas `lomiri-session` depende de `systemd --user` (`run-systemd-session`, `dbus-update-activation-environment --systemd`), incompatível com o nosso SysV init sem trabalho grande; stack mais pesada |
| **Plasma Mobile** | KDE | Plasma Nano/KWin (Qt/Kirigami) | Dialer, Spacebar, Settings, Angelfish, NeoChat, Tokodon, KClock, Kalk, Kasts | Apps nativos de celular, mas a stack KDE é notoriamente mais pesada (LWN: bem mais pesada que Phosh e Sxmo em aparelhos de 2 GB) |
| **Sxmo** | Alpine/Nura e Debian | Sway + wvkbd + bemenu + lisgd + foot | "Tudo roda em tela cheia"; chamadas/SMS via scripts `mmcli`; sem grade de apps com ícones | **O mais leve e um dos mais funcionais como telefone** (chamadas, SMS/MMS, notificações, bloqueio, câmera), mas a UX é por gestos/teclado/menus de texto — não é "apps com interface de celular" |
| **Phosh** (nosso atual) | GNOME libs + wlroots | Phoc + Phosh 0.46 | Ecossistema GTK4/libadwaita adaptativo | Não é o GNOME Shell: é um shell de celular leve-ish; o peso vem dos daemons GNOME e de apps desktop que instalávamos |

Conclusão da pesquisa: **não existe hoje uma opção "GNOME-free, leve, bonita e com suíte
móvel nativa" pronta no Debian/Devuan sem systemd**. As alternativas reais são:

1. **Phosh enxuto + curadoria de apps adaptativos** (Phosh não é o GNOME desktop; dá
   para cortar daemons e trocar todo app "de computador" por equivalente móvel);
2. **Sxmo como sessão "ultra-leve" opcional** (`sxmo-utils` 1.12 está no Debian 13);
3. **Maemo Leste/Hildon como experimento** (mesma base Devuan Excalibur, mas fora do
   Debian e com telefonia oFono/Telepathy);
4. Lomiri e Plasma Mobile: descartados como padrão por peso (Lomiri ainda exige
   `systemd --user`).

## 2. Phosh enxuto: histórico e estado atual (28–29/12/2026)

### 2.0 Limpeza de 29/12/2026 — estado atual

- **Removidos do aparelho e do overlay/build**: Firefox ESR + `firefox-esr-mobile-config`
  (não funcionava), Epiphany/WebKitGTK, `gnome-console` (kgx), PWAs YouTube, WhatsApp Web,
  Instagram, Gmail e Google Maps, helpers `devuan-mobile-webapp`/`devuan-mobile-apps-setup`,
  IA local (`devuan-mobile-ai`, llama.cpp/TIE, modelos GGUF, configs), `/swapfile` de 2 GiB
  e `zram-tools`/init `zramswap`, e os apps não essenciais Amberol, Clapper, Loupe,
  Papers, Portfolio, GNOME Text Editor, Weather, Maps, Clocks, Calculator, Calendar,
  `powersupply-gtk`, `phosh-tour`, `phosh-antispam`, `htop`, `squeekboard` (fica
  `phosh-osk-stub`). `gnome-contacts` permanece porque `gnome-calls` e `phosh-core`
  dependem dele; `tecla` permanece como dependência de `gnome-control-center`.
- **Base mantida para instalar depois**: `apt` + **Flatpak** com remoto **Flathub**
  (sistema), porém **sem nenhum app/runtime Flatpak instalado**; `xwayland` instalado
  mas desligado no `phoc.ini` (o usuário liga se precisar de app X11).
- **Grid do Phosh** (6 ícones): Terminal (Foot), Mobile Settings, Calls, Contatos, Settings e
  Chats. Dock (`sm.puri.phosh favorites`): Calls, Chats, Contatos e Terminal (sem o
  Epiphany que ficou órfão). Em 29/12 o **Black Box** (GTK4/VTE, ~134 MB de RSS, abertura
  lenta) foi removido e trocado por **foot 1.21** (Wayland nativo, ~18 MB de RSS, abertura
  imediata; `mobile.list` e `docs/APPS.md` atualizados; config em `~/.config/foot/foot.ini`
  com fonte 9pt/dpi-aware para 720×1640).
- **Leveza adicional**: `enable-animations=false` no dconf; `org.gnome.system.location
  enabled=false` e `gnss-bridged` não sobe no boot (GPS/GeoClue ficam instalados e
  desligados; `devuan-mobile-gps-test` removido); `greetd` desabilitado no init (subia
  um `agreety`/getty extra no VT7, ~11 MB); portal `xdg-desktop-portal-wlr` desativado
  (processo de ~58 MB; screencast por portal fica indisponível) e ativação D‑Bus de
  Contas Online/GOA mascarada (~24 MB; `goa-daemon`/`gvfs-goa-volume-monitor` não
  sobem); `NO_AT_BRIDGE=1` na sessão (sem ponte AT‑SPI por app GTK); polling do
  `devuan-mobile-bt-audio` com backoff (5 s nos primeiros ~2 min, depois 30 s); sem
  swap/zram. `phosh`, `phoc`, `phosh-osk-stub`, `gnome-calls`/`evolution-*` (ativados
  pelo gerenciador de chamadas do Phosh) e portais `phosh`/`gtk` continuam residentes.
- **Medição pós-limpeza (boot limpo, 29/12, 3.587 MB visíveis)**: ~680–720 MB em uso
  (~2,9 GB disponíveis), `Swap: 0`; nenhum processo de IA/PWA/Firefox/Epiphany/greetd/
  portal-wlr/goa; Wi‑Fi e modem OK (`mpss_up` ~7,25 s, 0 crashes). Evidência:
  `docs/evidence/phone-status-2026-12-29-cleanup.txt`.

### 2.1 Apps removidos em 28/12 (histórico; a maioria saiu de vez em 29/12)

| Antes | Por que saiu | Substituto móvel |
|---|---|---|
| `nautilus` | gerenciador de arquivos desktop | **Portfolio** (GTK4/libadwaita, feito para celular) |
| `eog` (Eye of GNOME) | visualizador desktop | **Loupe** (GNOME 48, adaptativo) |
| `epiphany-browser` | browser GNOME com UI desktop | Firefox ESR + `firefox-esr-mobile-config` em 28/12; **ambos removidos em 29/12** (sem navegador pré-instalado; instale depois se quiser) |
| `gnome-console` (kgx) | terminal genérico | Blackbox Terminal em 28/12; **substituído por Foot em 29/12** (Wayland, ~18 MB RSS) |
| `lollypop` | player de música pesado (Python/GTK3) | **Amberol** (GTK4/libadwaita, Rust, leve e adaptativo) |
| `network-manager-gnome` | nm-applet/nm-connection-editor desktop | quick settings de Wi-Fi/rede do próprio Phosh (já funcionando) |
| metapacote `phosh-full` | puxava avahi-daemon, cups-pk-helper, lollypop, desktop-base, etc. | `phosh-core` + `phosh-phone` + `phosh-pim` + apps escolhidos a dedo |

### 2.2 Apps móveis adicionados em 28/12 (o que ficou em 29/12)

Em 28/12 foram adicionados Firefox ESR + mobile-config, Amberol, Papers, Clapper,
GNOME Calculator/Calendar/Clocks/Weather/Maps, Loupe, Portfolio, GNOME Text Editor,
Blackbox Terminal, `phosh-antispam`, `callaudiod`, `wys`, `iio-sensor-proxy` e codecs
GStreamer. **Em 29/12 ficaram apenas**: **Foot** (único terminal, após substituir o Blackbox Terminal),
**Chatty** (SMS/MMS/Matrix/XMPP), **GNOME Calls**, **GNOME Contacts** (dependência de
Calls/Phosh), `callaudiod`, `wys`, `mmsd-tng`, `iio-sensor-proxy`, codecs GStreamer
(`libav`, `plugins-ugly`), `phosh-osk-stub` e os componentes do Phosh/Mobile Settings.
Os demais apps e o navegador foram removidos; `docs/APPS.md` ensina a reinstalar sob
demanda.

### 2.3 Sessão Phosh mais leve e corrigida

- `/usr/local/bin/devuan-mobile-session` agora inicia apenas 5 daemons `gsd-*`
  essenciais (`gsd-keyboard`, `gsd-media-keys`, `gsd-power`, `gsd-rfkill`,
  `gsd-screensaver-proxy`). Saíram `gsd-wacom` (mesa digitalizadora), `gsd-color`
  (colord), `gsd-wwan`, `gsd-usb-protection`, `gsd-housekeeping`,
  `gsd-a11y-settings` e `gsd-datetime` (~60–70 MB de RSS somados).
- **Bug de D-Bus corrigido**: o `dbus-daemon` da sessão subia antes do
  `WAYLAND_DISPLAY` existir; `Calls`, portais e outros serviços ativados por D-Bus
  falhavam com "cannot open display". Agora `dbus-update-activation-environment`
  exporta `WAYLAND_DISPLAY`, `XDG_*` depois que o phoc sobe.
- **Bug do diretório de runtime corrigido**: como a sessão é iniciada pelo SysV init
  (sem PAM/elogind), o elogind apagava `/run/user/1000` algum tempo depois do boot e o
  socket `wayland-0` sumia debaixo do phoc (o compositor continuava vivo mas ninguém
  conseguia conectar — `grim` dava "failed to create display"). O `XDG_RUNTIME_DIR` da
  sessão passou a ser `/run/devuan-mobile`, criado/limpo pelo
  `/etc/init.d/devuan-mobile-phosh`.
- O launcher limpa sockets `wayland-0*` órfãos antes de iniciar o phoc (evita o phosh
  subir antes do compositor em `service ... restart`).

### 2.4 Rádio no boot (`devuan-mobile-radio-fixup.sh`, chamado por `devuan-mobile-msm`)

- **MAC do Wi-Fi**: o `ath10k_snoc` não lê `wifimacaddr=` da cmdline Android; o MAC
  sorteado mudava a cada boot. O fixup espera o driver terminar de escolher o MAC
  aleatório e grava o primeiro MAC de `wifimacaddr=` na `wlan0` (confirmado:
  `0c:ec:8d:ca:cc:49`).
- **Bluetooth WCN3950**: o chip deste aparelho responde product `0x0f` / ROM `0x0102`
  / SoC `0x40070120` — é um **WCN3950** (patch 0008 no DTS usa
  `qcom,wcn3950-bt`, baixando `qca/cmbtfw12.tlv` + `qca/cmnv12.bin` em vez do
  `crbtfw12.tlv` inexistente). O probe do kernel acontece cedo demais (esgota os
  retries antes do combo ser alimentado pelo Wi-Fi). O fixup refaz o bind do serdev
  `serial0-0` (com o `bluetoothd` parado e religado em seguida), grava o `BD_ADDR` de
  `androidboot.btmacaddr=` via `btmgmt public-addr` e liga o `hci0`. Detalhe: logo após
  o bind o mgmt pode ficar preso por 1–5 min (o `btmgmt` pendura; `timeout -k` mata a
  tentativa); o script tenta de novo a cada 8 s até ~420 s de uptime. Em alguns boots
  ele sobe sozinho; em outros o mgmt só responde depois disso — o contorno verificado é
  rodar como root `btmgmt public-addr 0C:EC:8D:CA:CC:48`, que responde na hora, grava o
  BD_ADDR, baixa `cmbtfw12.tlv`/`cmnv12.bin` de novo e sobe o `hci0`. Resultado:
  `hci0 UP RUNNING`, `BD Address 0C:EC:8D:CA:CC:48`, `Powered: yes`. **Bring-up 100%
  automático do Bluetooth ainda é intermitente** (Wi-Fi/modem não dependem disso).

### 2.5 Medições no aparelho (boot limpo, 3.588 MB visíveis)

- Com a sessão completa (Phosh + GNOME Calls residente + portais + evolution + GOA):
  **~675–685 MB em uso** (~19% da RAM), ~2,6 GB livres + 520 MB em cache.
- Maiores consumos: `phosh` 239 MB, `phoc` 128 MB, `phosh-osk-stub` 68 MB,
  `gnome-calls` 56 MB (ativado pelo gerenciador de chamadas de emergência do Phosh),
  3 processos `xdg-desktop-portal*` ~80 MB, `evolution-*` ~70 MB, `goa-daemon` 23 MB,
  `gsd-*` ~70 MB.
- Wi-Fi e modem sobem sozinhos no boot: `wlan0` presente e escaneando redes;
  `remoteproc0/1/2` (modem/adsp/cdsp) `running`; `rmtfs`/`tqftpserv` rodando.
- Screenshot da sessão enxuta (lock screen, 720×1640, `grim` via SSH):
  `docs/evidence/phone-phosh-slim.png`.
- **Pós-limpeza de 29/12 (boot limpo, sem swap)**: `Mem: usada ~681–715 MB`,
  `disponível ~2,9 GB`; processos maiores: `phosh` ~230 MB, `phoc` ~129 MB,
  `phosh-osk-stub` ~77 MB, `gnome-calls --daemon` ~44 MB, `evolution-source-registry`/
  `addressbook-factory` ~73 MB (ativados por Calls), portais restantes ~30 MB
  (main+gtk/phosh), `gsd-*`/wireplumber/pipewire ~100 MB. Sem `goa-daemon`,
  `gnome-contacts`, `greetd`, `xdg-desktop-portal-wlr`, Firefox/Epiphany/PWA/IA.
  Medição bruta em `docs/evidence/phone-status-2026-12-29-cleanup.txt`.

## 3. Limitações atuais e próximos passos

- **Chamadas/SMS ainda não funcionam de verdade** porque o `ModemManager` recusa o
  modem QRTR sem uma porta de rede (`Failed to find a net port in the QMI modem`):
  falta o driver IPA do SM6115 (nó inexistente no `sm6115.dtsi` e sem `ipa_data` no
  mainline) + `rmnet`. Isso também bloqueia dados móveis. É o próximo item de driver
  para o celular funcionar como telefone; os drivers hoje embutidos (remoteproc, QRTR,
  rmtfs, tqftpserv) já deixam o MPSS de pé e os serviços QRTR (UIM, NAS, WDS, DMS…)
  aparecem no `qrtr-lookup`.
- **Câmera**: sem CAMSS para SM6115; Megapixels só entra quando a câmera funcionar.
- **Áudio**: ADSP/APR já sobem, mas faltam DTS do codec/amplificador, UCM do cebu e
  driver do amplificador; `callaudiod`/`wys` já estão instalados para quando o áudio
  existir.
- **Sensores**: falta `libssc` (não empacotado no Debian) + `sns_reg_config` do vendor.
- **Sxmo (sessão ultra-leve)**: `sxmo-utils` 1.12 está no Debian 13; seria uma opção
  de sessão alternativa no init (`sway` + `wvkbd` + menus), com consumo estimado
  ~250–350 MB no total, mas UX por gestos/menus de texto em vez de grade de apps.
  Precisa de device profile para `qcom,sm6115-motorola-cebu` e ajuste do
  `sxmo_hook_start.sh` (o pacote Debian referencia `superd`/`systemctl --user`).
- **Maemo Leste/Hildon**: mesma base Devuan Excalibur e visual realmente móvel/leve,
  mas exigiria adicionar o repositório deles (ou empacotar) e conviver com
  oFono/Telepathy em vez de ModemManager; candidato a "flavor" experimental.

## 4. Idioma, teclado e fuso (29/12/2026)

O usuário é brasileiro (ABNT2/pt-BR, fuso `America/Sao_Paulo`). O overlay
`extra/motorola-cebu` passa a aplicar estes padrões no rootfs:

| Item | Arquivo no overlay | Valor |
|---|---|---|
| Teclado do console/XKB | `etc/default/keyboard` | `XKBMODEL="pc105"`, `XKBLAYOUT="br"`, `XKBVARIANT=""`, `XKBOPTIONS=""`, `BACKSPACE="guess"` |
| Fuso horário | `etc/timezone` + symlink `etc/localtime` | `America/Sao_Paulo` → `../usr/share/zoneinfo/America/Sao_Paulo` |
| Teclado GNOME/Phosh e OSK | `etc/dconf/db/local.d/00-devuan-mobile` | `[org/gnome/desktop/input-sources]` `sources=[('xkb', 'br')]`, `xkb-options=@as []` |
| Relógio do Phosh | idem | `[org/gnome/desktop/interface]` `clock-format='24h'`, `clock-show-date=true`, `clock-show-weekday=true` |
| Fuso automático | idem | `[org/gnome/desktop/datetime]` `automatic-timezone=false` |
| Animações (interface leve) | idem | `[org/gnome/desktop/interface]` `enable-animations=false` |
| Localização | idem | `[org/gnome/system/location]` `enabled=false` (padrão; religar GPS em `docs/APPS.md`) |

- No XKB o layout `br` padrão já é **ABNT2**; por isso `XKBVARIANT=""` (não é
  preciso usar a variante `abnt2`). O mesmo vale para o input-source
  `('xkb', 'br')` ("Portuguese (Brazil)" nas configurações do GNOME).
- O teclado virtual `phosh-osk-stub` (e o `gsd-keyboard`/`phoc`) segue o
  input-source do GNOME: com `sources=[('xkb', 'br')]` ele já sobe em
  pt-BR/ABNT2, sem precisar de configuração própria do OSK.
- O `system-db:local` do dconf só vale enquanto o usuário não sobrescrever a
  chave no dconf pessoal (`user-db:user` tem prioridade sobre o `local`).
- O relógio usa o fuso do sistema via `/etc/localtime` (glibc/GLib); não depende
  do `gsd-datetime`, que não roda na sessão enxuta. O `automatic-timezone=false`
  é explícito para o fuso não mudar sozinho pela localização.

### Como mudar depois

```sh
# Teclado (GNOME/Phosh): pelo painel de Regiao e Idioma (se instalado) ou:
gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'br')]"
gsettings set org.gnome.desktop.input-sources xkb-options "[]"
# Para voltar ao padrão do sistema (apaga a chave do usuário):
gsettings reset org.gnome.desktop.input-sources sources

# Relógio 12h/24h:
gsettings set org.gnome.desktop.interface clock-format 12h   # ou 24h

# Fuso horário (root; não há systemd/timedatectl no aparelho):
ln -sf /usr/share/zoneinfo/America/Sao_Paulo /etc/localtime
echo America/Sao_Paulo > /etc/timezone
# reinicie a sessão para o painel/relógio reler o fuso:
service devuan-mobile-phosh restart
```

Para ver o que está valendo: `gsettings get org.gnome.desktop.input-sources
sources`, `gsettings get org.gnome.desktop.interface clock-format`,
`readlink /etc/localtime` e `cat /etc/timezone`.

### Idioma (locale pt-BR) — aplicado no build e na sessão

- `mobile/packages/cebu.list` inclui `locales`; o `build-rootfs.sh` descomenta
  `pt_BR.UTF-8 UTF-8` em `/etc/locale.gen`, roda `locale-gen pt_BR.UTF-8` e
  `update-locale LANG=pt_BR.UTF-8` no chroot.
- O `devuan-mobile-session` exporta `LANG=pt_BR.UTF-8` e
  `LANGUAGE=pt_BR:pt:en` **antes** do `exec dbus-run-session` (quando o locale
  existe em `locale -a`), então o `dbus-daemon`, o Phosh e os serviços
  ativados por D-Bus herdam o idioma. Sem o locale gerado, nada é forçado
  (evita avisos); por isso o aparelho atual recebeu `locales` + `locale-gen`
  ao vivo também.
- `TZ` não é necessário: glibc/GLib leem `/etc/localtime` (o build agora aponta
  para `America/Sao_Paulo` em vez de UTC).
- O `build-rootfs.sh` **não cria PWAs nem instala apps**; a interface sobe com
  locale pt‑BR, teclado ABNT2, fuso de São Paulo, relógio 24 h, localização
  desligada e animações desligadas (ver `docs/APPS.md` para instalar apps depois).
