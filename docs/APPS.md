# Apps no Devuan Mobile (jeito "celular", sem Android)

O aparelho roda **Devuan/Phosh** (Wayland, tela 720×1640, 4 GB). Não dá para usar
o mesmo modelo de App Store do iPhone/Android, então o método é em **camadas**:
quanto mais cedo na lista, melhor a integração com o aparelho.

## 1. Apps nativos adaptativos (melhor experiência)

São apps GTK/Libadwaita feitos (ou adaptados) para tela de celular, já no
rootfs e no grid do Phosh:

- **Comunicação/PIM**: Calls, Chatty (SMS/MMS), Contatos, Calendário, Relógios,
  Calculadora, Tempo, Mapas (`org.gnome.Maps`, usa GeoClue/GNSS).
- **Internet/mídia**: Firefox ESR + `firefox-esr-mobile-config` (UI tátil),
  Epiphany (GNOME Web/WebKitGTK), Amberol (música local), Loupe (fotos),
  Papers (PDF), Clapper (vídeo), Blackbox (arquivos).
- **Sistema**: Terminal (`kgx` / `gnome-console`), Configurações do Phosh
  (`phosh-mobile-settings`), Câmera do sistema (quando os drivers OV64B/OV16A1Q
  existirem), Gravador de som, Lanterna (flash LED).
- Instalar mais apps nativos: `sudo apt install <pacote>` (repositórios
  Devuan/Debian trixie arm64; procurar pacotes com suporte móvel/Phosh).

## 2. Apps web / PWA (atalho de site no grid, janela própria)

Para serviços que só existem na web (YouTube, WhatsApp Web, Instagram, e-mail,
bancos via site, etc.) use o helper **`devuan-mobile-webapp`**, que cria um ícone
no grid do Phosh e abre o site no Epiphany em **modo aplicativo**
(`--application-mode`), com perfil isolado por app (cookies/login separados, sem
barra de abas):

```sh
# criar/atualizar (id, url, nome, ícone opcional)
devuan-mobile-webapp add youtube https://m.youtube.com/ "YouTube" web-browser
devuan-mobile-webapp add whatsapp https://web.whatsapp.com/ "WhatsApp" web-browser

# listar / remover
devuan-mobile-webapp list
devuan-mobile-webapp remove youtube

# instalar/atualizar o conjunto padrão de PWAs (idempotente, como devuan)
devuan-mobile-apps-setup
```

O launcher fica em
`~/.local/share/applications/org.gnome.Epiphany.WebApp_<id>.desktop` — o nome do
arquivo é o **app-id** do Epiphany (`org.gnome.Epiphany.WebApp_<id>`), então o
Phosh encontra o app e agrupa a janela no ícone certo (sem o erro
`Could not find application for app-id 'org.gnome.Epiphany.WebApp_<id>'`). O
perfil fica em
`~/.local/share/devuan-mobile-webapps/org.gnome.Epiphany.WebApp_<id>` (com o
arquivo `.app` que o Epiphany exige) e o mesmo `.desktop` é copiado para
`~/.local/share/xdg-desktop-portal/applications/` (exigência do Epiphany 48
para o portal DynamicLauncher). O helper também define `StartupWMClass` igual ao
app-id e `Icon` (padrão `web-browser`).

- **Conjunto padrão**: `devuan-mobile-apps-setup` (em `/usr/local/bin`) roda como
  o usuário `devuan` (sem root, `HOME=/home/devuan`) e instala/atualiza, de
  forma idempotente (não apaga logins/perfis): **YouTube** (`m.youtube.com`),
  **WhatsApp Web** (`web.whatsapp.com`), **Instagram** (`www.instagram.com`),
  **Gmail** (`mail.google.com`) e **Google Maps** (`www.google.com/maps/`).
  Pode ser chamado no primeiro boot/overlay ou a qualquer momento; rode
  `devuan-mobile-webapp list` para conferir. Para outros apps (ex.: Google
  Drive), use `devuan-mobile-webapp add drive https://drive.google.com/ "Drive"`.
- **Instalações antigas**: o launcher legado
  `~/.local/share/applications/devuan-webapp-<id>.desktop` não batia com o
  app-id do Epiphany. Rode `devuan-mobile-apps-setup` (para os apps padrão) ou
  repita o `devuan-mobile-webapp add <id> <url> <nome>` de cada app: o helper
  cria o launcher novo, remove o antigo e preserva o perfil. `remove <id>`
  apaga o launcher novo, o legado, o arquivo do portal e o perfil; `list`
  marca launchers antigos como `[legado; rode add de novo]`.
- Na primeira abertura o Epiphany leva alguns segundos (cria perfil/WebKit).
- Dica: use sempre a URL **mobile** do site (`m.youtube.com`, `m.facebook.com`,
  `web.whatsapp.com`) para a interface caber na tela.
- Limitações: é WebKitGTK (não é Chrome); alguns sites podem pedir DRM
  (Netflix/Spotify) ou notificações push que não funcionam 100%. Login Google
  (Gmail/Drive/YouTube) pode ser recusado ou pedir verificação por considerar o
  WebKitGTK um navegador não suportado — se acontecer, use o Firefox ESR para
  esses serviços. WhatsApp Web e Instagram podem exibir aviso de navegador não
  suportado (e chamadas de vídeo não são garantidas), mas a página costuma abrir.

## 3. Flatpak + Flathub (apps sandbox, versões mais novas)

O `flatpak` está instalado e o repositório **Flathub** já configurado como
sistema; a sessão (`devuan-mobile-session`) exporta `XDG_DATA_DIRS` com
`/var/lib/flatpak/exports/share` e `~/.local/share/flatpak/exports/share`, então
os apps instalados aparecem automaticamente no **grid do Phosh**.

```sh
flatpak search <nome>                       # procurar
sudo flatpak install flathub <app-id>       # instalar (sistema)
flatpak run <app-id>                        # abrir
flatpak list                                # instalados
sudo flatpak uninstall <app-id>             # remover
```

- Prefira apps com UI adaptativa (GNOME Circle/Phosh): ex. Fractal (Matrix),
  Shortwave/Fragments, Pods, Telegram? (verifique a interface no Flathub antes).
- Os runtimes ficam em `/var/lib/flatpak` (~centenas de MB cada; há ~100 GiB
  livres no aparelho).
- Portais (`xdg-desktop-portal` + `xdg-desktop-portal-phosh`) já estão na
  sessão; se um app sandbox reclamar de seletor de arquivos/notificações, é a
  primeira coisa a verificar.

## 4. Waydroid (apps Android) — opcional, experimental

Para algum app que **só existe no Android** (banco, app de rede social), a saída
é o Waydroid (container Android sobre binder/LXC com Android em uma janela
Wayland). Neste aparelho:

- **Pré-requisitos no kernel**: `PSI`, `memfd`, namespaces, cgroups
  (`device`, `freezer`) já estão habilitados; **falta o binder**. Nesta árvore
  (7.4-next) o binder C antigo não existe: só há o **binder em Rust**
  (`CONFIG_ANDROID_BINDER_IPC_RUST`, que exige `CONFIG_RUST`/bindgen no build
  do kernel) — seria preciso habilitar o toolchain Rust do kernel ou fazer
  backport do binder C. Ou seja, o kernel **não está pronto** para Waydroid hoje.
- **Não está instalado**: o Devuan Excalibur (base Debian trixie) não tem pacote `waydroid`;
  exigiria o repositório do Waydroid, baixar imagem Android (~1 GiB), configurar
  LXC/rede/gráficos (GBM/SwiftShader no Adreno 610) e testar. Com 4 GB de RAM o
  desempenho tende a ser modesto, e apps com Play Integrity/Google Play
  certificado (bancos, WhatsApp oficial) podem recusar ou precisar de microG.
- É o último recurso; para WhatsApp/YouTube/sites prefira PWA (camada 2) ou
  apps nativos/Flatpak (camadas 1 e 3).

## Resumo prático

| Você quer... | Use |
|---|---|
| Telefone, SMS, contatos, agenda, relógio, mapas | apps nativos (camada 1) |
| YouTube, WhatsApp Web, site de banco, webmail | PWA do Epiphany (camada 2) |
| App Linux mais novo/isolado (Fractal, Shortwave, etc.) | Flatpak/Flathub (camada 3) |
| App exclusivo de Android | Waydroid (camada 4, futuro/experimental) |
| App da Apple (iMessage, FaceTime, Apple Pay/Watch) | não existe equivalente |

Arquivos de referência no overlay: `usr/local/bin/devuan-mobile-webapp`,
`usr/local/bin/devuan-mobile-apps-setup`,
`usr/share/applications/devuan-mobile-gps-test.desktop`, e no aparelho
`~/.local/share/applications/org.gnome.Epiphany.WebApp_youtube.desktop` (exemplo),
`~/.local/share/xdg-desktop-portal/applications/org.gnome.Epiphany.WebApp_youtube.desktop`,
`etc/dconf/profile/user` + `etc/dconf/db/local.d/00-devuan-mobile`.
