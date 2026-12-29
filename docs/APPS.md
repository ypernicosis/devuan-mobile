# Instalar apps no Devuan Mobile (opcional, sob demanda)

O rootfs padrão do `motorola-cebu` é **enxuto de propósito**: não vem com
navegador, PWAs, apps do Google/WhatsApp, apps de mídia/escritório nem IA
(`llama.cpp`) pré-instalados. A ideia é o celular ficar leve e você instalar
o que precisar quando precisar — do jeito que preferir.

## 1. O que já vem no aparelho (essencial)

- **Phosh 0.46** (Phoc, Phosh, phosh-osk-stub com teclado ABNT2, Mobile Settings,
  Settings) — interface em português, fuso de São Paulo, relógio 24 h.
- **Telefone/SMS/contatos**: Calls, Chats (Chatty), Contatos, Anti-Spam não
  (removido), mais as dependências `mmsd-tng`, `callaudiod`, ModemManager.
- **Terminal**: **Foot** (Wayland nativo, leve e rápido; ~18 MB de RSS; substituiu o Black Box, que era lento/pesado e foi removido — `gnome-console`/kgx também foi removido). O teclado virtual do Phosh abre deslizando de baixo para cima na tela (terminais não abrem o teclado sozinhos ao toque).
- **Base para instalar apps**: `apt` (Devuan Excalibur) e **Flatpak** com o
  repositório **Flathub** já configurado, porém **sem nenhum app ou runtime
  Flatpak instalado**.
- **Hardware**: Wi‑Fi, Bluetooth, áudio, sensores, Type‑C/carga,
  suspensão/painel e a correção do crash do modem (`docs/MODEM.md`).
- **GPS/GeoClue**: os pacotes e o `gnss-bridged` continuam no rootfs, mas
  **desligados por padrão** (localização `false` no dconf e bloco comentado em
  `/etc/init.d/devuan-mobile-msm`). Veja a seção 6 para religar.

Apps visíveis no grid após a limpeza: **Terminal (Foot), Mobile Settings, Calls,
Contatos, Settings e Chats** (o Phosh pode mostrar o dock com Calls, Chats,
Contatos e Terminal).

## 2. Apps nativos via APT (método recomendado)

```sh
sudo apt update
sudo apt install --no-install-recommends <pacote>
```

O `.desktop` instalado pelo `apt` aparece no grid do Phosh na hora (ou depois
de reabrir a grade). Exemplos (não instalados por padrão):

| Você quer... | Pacote(s) |
|---|---|
| Navegador | `firefox-esr` (pesado; o mobile-config antigo não funcionava bem no cebu), `epiphany-browser` (WebKitGTK) ou `chromium` |
| Mapas | `gnome-maps` (requer religar GPS/GeoClue — seção 6) |
| Previsão do tempo | `gnome-weather` |
| Relógio/despertador, calculadora | `gnome-clocks`, `gnome-calculator` |
| Arquivos, fotos, editor de texto | `portfolio-filemanager`, `loupe`, `gnome-text-editor` |
| Música/vídeo/fotos | `amberol`, `clapper`, `papers` |
| Outros apps móveis GTK4/libadwaita | procure em <https://linuxphoneapps.org> e instale pelo nome do pacote Devuan/Debian |

Dica: use `apt search <nome>` para achar o nome exato do pacote e
`apt-cache show <pacote>` para ver tamanho/dependências antes de instalar.
Evite `--no-install-recommends` só quando quiser os extras recomendados pelo
pacote (muitos apps trazem Epiphany/Console/Help como recomendação — por isso
o build usa `--no-install-recommends`).

## 3. Apps web / PWA (opcional; requer Epiphany)

O helper `devuan-mobile-webapp` e o `devuan-mobile-apps-setup` existiam em
commits antigos (`2d448ae`) e foram **removidos do overlay** junto com os PWAs
de YouTube, WhatsApp Web, Instagram, Gmail e Google Maps — nada é criado
automaticamente. Se quiser um site como app:

```sh
sudo apt install --no-install-recommends epiphany-browser

# abrir um site em modo aplicativo, com perfil isolado (exemplo):
mkdir -p ~/.local/share/devuan-mobile-webapps/org.gnome.Epiphany.WebApp_youtube
: > ~/.local/share/devuan-mobile-webapps/org.gnome.Epiphany.WebApp_youtube/.app
epiphany --application-mode \
  --profile="$HOME/.local/share/devuan-mobile-webapps/org.gnome.Epiphany.WebApp_youtube" \
  "https://m.youtube.com/"
```

Para integração completa com o grid (launcher `org.gnome.Epiphany.WebApp_<id>.desktop`
+ cópia em `~/.local/share/xdg-desktop-portal/applications/`), o helper antigo
continua disponível no histórico do git:

```sh
git -C /home/devuan/devuan-mobile show 2d448ae:extra/motorola-cebu/usr/local/bin/devuan-mobile-webapp > ~/.local/bin/devuan-mobile-webapp
chmod +x ~/.local/bin/devuan-mobile-webapp
~/.local/bin/devuan-mobile-webapp add youtube https://m.youtube.com/ "YouTube" web-browser
```

Limitações: Epiphany é WebKitGTK (não é Chrome); alguns sites pedem DRM
(Netflix/Spotify) ou notificações push que não funcionam 100%, e login Google
(Gmail/YouTube) pode ser recusado ou pedir verificação por considerar o
WebKitGTK um navegador não suportado. WhatsApp Web e Instagram podem exibir
aviso de navegador não suportado. Não instale nada disso se não for usar.

## 4. Flatpak + Flathub (base pronta, sem apps)

O `flatpak` está instalado e o remoto `flathub` é de sistema, mas **não há
apps nem runtimes Flatpak instalados**:

```sh
flatpak remote-list                         # flathub (system)
flatpak search org.gnome.Weather            # procura
sudo flatpak install flathub org.gnome.Weather
flatpak list --app                          # lista os instalados
sudo flatpak uninstall org.gnome.Weather    # remove
sudo flatpak uninstall --unused             # remove runtimes órfãos
```

A sessão já exporta `XDG_DATA_DIRS` com `/var/lib/flatpak/exports/share` e
`~/.local/share/flatpak/exports/share`, então os ícones dos apps Flatpak
aparecem no grid do Phosh. Instalar um Flatpak traz o runtime
(`org.gnome.Platform` etc.), que ocupa centenas de MB; remova com
`flatpak uninstall --unused` quando não estiver usando.

## 5. Waydroid (apps Android) — experimental, não instalado

O kernel atual tem `PSI`, cgroups e `memfd`, mas o binder desta árvore é só
em Rust (`CONFIG_ANDROID_BINDER_IPC_RUST`, `CONFIG_RUST` desligado); Waydroid
exigiria habilitar Rust/binder (ou backport do binder C), imagem Android,
LXC e GPU. Com 4 GB de RAM o desempenho seria modesto e apps com Play
Integrity/Google Play certificado podem recusar. É o último recurso; para
sites e mensageiros prefira apps nativos (apt) ou PWA quando precisar.

## 6. GPS/GeoClue (opcional)

Por padrão a localização fica desligada e o `gnss-bridged` não sobe no boot.
Para usar Mapas/GPS:

```sh
sudo apt install --no-install-recommends gnome-maps geoclue-2.0 gir1.2-geoclue-2.0
# 1) edite /etc/init.d/devuan-mobile-msm e descomente as 4 linhas do bloco
#    "if [ -x /usr/bin/gnss-bridged ] ..." (seção GPS/GNSS)
sudo nano /etc/init.d/devuan-mobile-msm
sudo /etc/init.d/devuan-mobile-msm restart
# 2) ative a localização no dconf do usuário (como devuan, na sessão):
gsettings set org.gnome.system.location enabled true
```

O `gnss-bridged` (QMI LOC via QRTR) e o drop-in
`/etc/geoclue/conf.d/50-gnss-bridged.conf` continuam no rootfs. O fuso e o
relógio **não** dependem de localização (são fixos em `America/Sao_Paulo` +
NTP).

## 7. X11 (opcional)

O `phoc.ini` está com `xwayland=false` para economizar o processo Xwayland.
Se instalar um app que só roda em X11, troque para `xwayland=true` em
`/etc/phosh/phoc.ini` e reinicie a sessão (o pacote `xwayland` já está
instalado).

## Resumo prático

| Você quer... | Use |
|---|---|
| App nativo | `sudo apt install --no-install-recommends <pacote>` (seção 2) |
| Site como app (PWA) | instalar `epiphany-browser` antes (seção 3) |
| App moderno/isolado | `sudo flatpak install flathub <app>` (seção 4) |
| GPS/Mapas | religar localização e `gnss-bridged` (seção 6) |
| App exclusivo Android | Waydroid (seção 5, futuro/experimental) |

Arquivos de referência no overlay: `etc/dconf/profile/user`,
`etc/dconf/db/local.d/00-devuan-mobile` (idioma/teclado/fuso/relógio/dock) e
`etc/phosh/phoc.ini`. Evidência da limpeza:
`docs/evidence/phone-status-2026-12-29-cleanup.txt`.
