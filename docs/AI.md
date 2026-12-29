# IA local no Devuan Mobile (llama.cpp)

O Moto G9 Power (`cebu`) é um aparelho de **4 GB de RAM** (≈3,5 GB visíveis),
8 núcleos Cortex-A73/A53 **sem dotprod** e **sem NPU/GPU utilizável no kernel
mainline**. Dá para rodar modelos de linguagem pequenos (GGUF Q4, ~0,3–1 GB)
na CPU com o **llama.cpp** (`llama-server`), com interface web local em
`http://127.0.0.1:8080`, sem depender da nuvem.

Decisões deste stack:

- **CPU only** (`-ngl 0`): o Adreno 610 não é usado para inferência e a NPU
  (Hexagon) não tem driver mainline — não existe caminho livre para usá-la.
- **Modelo padrão pequeno**: Qwen2.5-1.5B-Instruct Q4_K_M (~1 GB), com
  **fallback leve** SmolLM2-360M-Instruct Q4_K_M (~0,26 GiB) se o download
  falhar ou se o aparelho precisar de mais folga.
- **Compilação nativa no celular** (`-DGGML_NATIVE=ON`, CMake Release),
  binário em `/home/devuan/llama.cpp/build/bin/llama-server`.
- **Sem `LLAMA_CURL`**: os GGUF são baixados por `curl`/`wget` direto do
  Hugging Face para `/home/devuan/models/` (com retomada de `.part`).
- **Swap de 2 GiB**: zram (`zram-tools` + `/etc/default/zramswap`) quando o
  kernel tem `CONFIG_ZRAM`; no kernel atual do cebu (sem zram) o `setup` usa
  automaticamente `/swapfile` de 2 GiB via `fstab` para dar folga ao
  Phosh/navegador (ver seção 5).
- **Servidor sob demanda**: **não sobe no boot** (economiza RAM, bateria e
  tempo de boot). O atalho no grid do Phosh chama `devuan-mobile-ai web`, que
  inicia o servidor e abre a interface.

## 1. Arquivos no overlay (`extra/motorola-cebu`)

| Arquivo | Função |
|---|---|
| `usr/local/bin/devuan-mobile-ai` | CLI/serviço: `setup`, `start`, `stop`, `status`, `web`, `logs`, `models`, `model`, `update` |
| `usr/share/applications/devuan-mobile-ai.desktop` | Atalho **IA local (llama.cpp)** no grid do Phosh (`Exec=devuan-mobile-ai web`, ícone `applications-science`) |
| `etc/init.d/zramswap` | Init LSB que ativa o swap zram no boot chamando `/usr/sbin/zramswap` (o pacote `zram-tools 0.3.7` só traz unidade systemd) |
| `docs/AI.md` | Este documento |

Não foi criado `/etc/init.d/devuan-mobile-ai` (ver seção 9). O
`mobile/scripts/build-rootfs.sh` lista `devuan-mobile-ai` e
`etc/init.d/zramswap` no `chmod 755` do overlay (os dois também estão com
bit `+x` no repositório). O `devuan-mobile-ai.desktop` em
`/usr/share/applications` já aparece sozinho no grid do Phosh.

## 2. Preparação (uma vez)

No terminal do celular, como usuário `devuan` (**não** use `sudo` na frente;
o script chama `sudo` só quando precisa):

```sh
devuan-mobile-ai setup
```

O que ele faz, em ordem e de forma idempotente (pode repetir sem medo):

1. **Dependências**: confere `gcc`/`g++`/`make` (`build-essential`), `cmake`,
   `git` e `curl`/`wget`. Se faltar algo, **mostra o comando exato** e para,
   a menos que você use `--install-deps` (aí instala via `apt-get` com `sudo`:
   `build-essential cmake git curl`). Não é preciso `clang`.
2. **Swap (2 GiB)**: tenta o **zram** primeiro — grava `/etc/default/zramswap`
   com `ALGO=lz4`, `SIZE=2048`, `PRIORITY=100` (sem `PERCENT`, que tem
   precedência sobre `SIZE`; o arquivo antigo é salvo como `.bak.<data>`),
   ativa agora com `/usr/sbin/zramswap start` e habilita no boot com
   `update-rc.d zramswap defaults` (via `/etc/init.d/zramswap` do overlay).
   Se já houver zram ativo, não mexe no swap em uso; o tamanho novo vale no
   próximo boot. **No kernel atual do cebu (`CONFIG_ZRAM` não definido)** o
   zram falha e o script cai automaticamente para um **swap em arquivo**
   (`/swapfile`, 2 GiB, prioridade 10, ativado no boot pelo `swapon -a` via
   `/etc/fstab`) — mais lento que zram, mas evita OOM (ver seção 5).
3. **llama.cpp**: clona `https://github.com/ggml-org/llama.cpp.git` (depth 1)
   em `/home/devuan/llama.cpp` e compila:
   ```sh
   cmake -S /home/devuan/llama.cpp -B /home/devuan/llama.cpp/build \
       -DCMAKE_BUILD_TYPE=Release -DGGML_NATIVE=ON -DLLAMA_CURL=OFF \
       -DLLAMA_BUILD_TESTS=OFF
   cmake --build /home/devuan/llama.cpp/build --config Release -j8
   ```
   Na primeira vez leva **vários minutos** (10–30 min no aparelho): deixe na
   tomada e evite usar o celular para outras tarefas pesadas. Se interromper,
   rode `setup` de novo (o build continua de onde parou). `setup --rebuild`
   força recompilar; se faltar memória com 8 jobs, use
   `DEVUAN_AI_JOBS=4 devuan-mobile-ai setup --rebuild`.
4. **Modelo GGUF**: baixa para `/home/devuan/models/` com `curl -L -C -`
   (retoma `.part` interrompido) e confere o magic `GGUF` e o tamanho mínimo.
   O padrão é `qwen2.5-1.5b`; escolha outro com `setup --model NOME`. Se o
   download do modelo escolhido **falhar**, o script avisa em destaque (URL,
   comando manual e caminho) e tenta automaticamente o **fallback**
   `smollm2-360m`; se o fallback também falhar, sai com erro sem deixar
   arquivo corrompido no lugar.

Ao final ele grava o modelo ativo em
`/home/devuan/.config/devuan-mobile-ai/config` e mostra os próximos passos.

### Modelos disponíveis

Todos são GGUF Q4_K_M do repositório `bartowski` no Hugging Face, em
`https://huggingface.co/bartowski/<repo>/resolve/main/<arquivo>` (URLs fixas
no próprio script, fáceis de trocar se um arquivo mudar de nome):

| Nome (`model NOME`) | Arquivo / repositório | Tamanho | RAM aprox. com `CTX=2048` | Observação |
|---|---|---|---|---|
| `qwen2.5-1.5b` | `Qwen2.5-1.5B-Instruct-Q4_K_M.gguf` (`Qwen2.5-1.5B-Instruct-GGUF`) | 940 MiB (~0,92 GiB) | ~1,2–1,6 GiB | **padrão**; melhor equilíbrio qualidade × velocidade, bom em português |
| `llama3.2-1b` | `Llama-3.2-1B-Instruct-Q4_K_M.gguf` (`Llama-3.2-1B-Instruct-GGUF`) | 770 MiB | ~1,0–1,4 GiB | alternativa de 1B; inglês melhor que português |
| `qwen2.5-0.5b` | `Qwen2.5-0.5B-Instruct-Q4_K_M.gguf` (`Qwen2.5-0.5B-Instruct-GGUF`) | 379 MiB | ~0,6–0,9 GiB | leve e rápido; respostas mais simples |
| `smollm2-360m` | `SmolLM2-360M-Instruct-Q4_K_M.gguf` (`SmolLM2-360M-Instruct-GGUF`) | 258 MiB | ~0,4–0,7 GiB | **fallback**; ótimo para testar e respostas curtas |
| `qwen2.5-3b` | `Qwen2.5-3B-Instruct-Q4_K_M.gguf` (`Qwen2.5-3B-Instruct-GGUF`) | 1,79 GiB (~1,93 GB) | ~2,3–2,8 GiB | **experimental**; com 3,5 GB de RAM pode faltar memória (OOM) |

Listar / trocar de modelo:

```sh
devuan-mobile-ai models                 # tabela: tamanho, baixado?, ativo
devuan-mobile-ai model qwen2.5-0.5b     # baixa se faltar e passa a usar; reinicia se estiver rodando
devuan-mobile-ai setup --model smollm2-360m   # baixa outro modelo no setup
```

> O `llama.cpp` é compilado com `LLAMA_CURL=OFF`, então não use `llama-server
> -hf ...`; o download é responsabilidade do `devuan-mobile-ai` (ou baixe
> manualmente e copie o `.gguf` para `/home/devuan/models/` com o nome da
> tabela).

## 3. Iniciar, parar e acompanhar

```sh
devuan-mobile-ai start            # sobe em 127.0.0.1:8080 (modelo do config)
devuan-mobile-ai start --model qwen2.5-0.5b   # usa outro modelo e o torna ativo
devuan-mobile-ai status           # PID, URL, modelo, RAM RSS, swap e temperatura
devuan-mobile-ai web              # sobe (se preciso) e abre a interface web
devuan-mobile-ai logs [-f]        # últimas 100 linhas do log (-f acompanha)
devuan-mobile-ai stop             # encerra e libera a RAM
devuan-mobile-ai update           # git pull --ff-only + rebuild; reinicia se rodava
```

O `start` roda o `llama-server` com flags conservadoras para 4 GB:

```text
llama-server -m <modelo.gguf> --host 127.0.0.1 --port 8080 \
    -ngl 0 -c 2048 -t 6 [--jinja]
```

- `-ngl 0`: zero camadas na GPU (CPU only; não há backend Vulkan/OpenCL
  usado aqui).
- `-c 2048`: contexto de 2048 tokens; suficiente para conversas normais e
  mantém o cache KV pequeno.
- `-t 6`: 6 dos 8 núcleos; sobram 2 para o Phosh e o navegador. Baixe para 4
  se quiser menos calor.
- `--jinja`: habilitado só se o binário compilado listar essa opção no
  `--help` (ativa os templates de chat do modelo).
- **mmap fica no padrão** (não usamos `--no-mmap`): os pesos são mapeados do
  arquivo `.gguf` e o kernel pode descartar páginas sob pressão; com o zram
  ativo, o restante da memória anônima é comprimido em swap. Não use `--mlock`.

Arquivos de estado e log:

- Config: `/home/devuan/.config/devuan-mobile-ai/config` (editável; reinicie o
  servidor depois de mudar). Chaves: `MODEL`, `THREADS` (6), `CTX` (2048),
  `HOST` (`127.0.0.1`), `PORT` (8080).
- PID e modelo atual: `/home/devuan/.local/state/devuan-mobile-ai/`.
- Log: `/run/devuan-mobile/llama-server.log` (diretório de runtime da sessão
  Phosh, gravável pelo `devuan`); se não existir, `/tmp/devuan-mobile-ai-<uid>/llama-server.log`.
  `devuan-mobile-ai logs` mostra o caminho em uso.

`status` sai com código **0** quando está rodando e **3** quando está parado;
`start` e `stop` são idempotentes (repetir não quebra). O `start` espera o
`/health` responder (até ~60 s) antes de dizer "pronto"; se o processo morrer
durante a carga, ele mostra as últimas linhas do log.

### Ajustes úteis no config

```sh
# exemplo de /home/devuan/.config/devuan-mobile-ai/config
MODEL=qwen2.5-1.5b
THREADS=6    # 4 = menos calor, um pouco mais lento
CTX=2048     # 4096 usa mais RAM no cache KV; 1024 alivia
HOST=127.0.0.1
PORT=8080
```

## 4. Limites realistas em 4 GB (e o papel do zram)

- **Medido no cebu em 29/12/2026 (Phosh ativo, `/swapfile` de 2 GiB):**
  `llama-server` com Qwen2.5-1.5B-Instruct Q4_K_M ficou com **RSS ~1081 MiB**,
  gerou **29 tokens em 3,97 s (~7,06 tok/s)**, leu 53 tokens de prompt a
  **12,8 tok/s** (8,2 s no total, resposta em português correta) e a maior
  temperatura logo depois foi **~64 °C**. A RAM disponível ficou em ~2,9 GiB
  durante o teste; `system`/`user`/Phosh continuaram rodando.
- O aparelho tem ~3,5 GB visíveis. O Phosh + Epiphany/WebKit já ocupam
  tipicamente ~1,0–1,5 GB; o `llama-server` com Qwen 1.5B Q4 e `CTX=2048`
  soma ~1,2–1,6 GiB de RSS. **Cabe**, mas fica perto do limite quando o
  navegador tem várias abas ou há apps Flatpak pesados abertos.
- O **zram** é swap comprimido **dentro da RAM**: `SIZE=2048` reserva até
  2 GiB de espaço virtual, mas usa RAM física proporcional ao que está
  comprimido (com `lz4`, algo como 2:1 a 3:1 em texto — ~2 GiB de zram
  seguram ~4 GiB de páginas trocadas). Ele não "adiciona 2 GB grátis": se o
  aparelho passar a trocar muito, a inferência fica lenta. O ganho real é não
  precisar matar o Phosh/navegador quando o modelo cresce.
- **Modelos maiores**: `qwen2.5-3b` (~1,8 GiB só de pesos) é experimental e
  pode estourar a memória com o Phosh aberto; modelos 7B+ não são viáveis no
  aparelho (use o Ollama no Mac, seção 7). Rode **um** modelo por vez.
- **Velocidade**: medido ~7 tok/s no 1.5B Q4 com 6 threads (pode cair com
  calor/throttling; 4 threads esquenta menos); 0.5B/360M são bem mais
  rápidos (mais de 10 tok/s). O primeiro carregamento depois do `start` leva
  ~5–40 s (no teste levou poucos segundos); a leitura do prompt (prefill)
  também demora. Os tempos aparecem no log e na própria interface web.
- **Ociosidade**: pare o servidor quando não estiver usando
  (`devuan-mobile-ai stop`) — ele segura ~1–1,5 GiB de RAM e consome bateria.

## 5. Swap: zram (quando o kernel suporta) e fallback em arquivo

O pacote `zram-tools` 0.3.7 do Devuan/Debian só traz uma unidade systemd, que
não roda neste sistema (SysV init). Por isso o overlay inclui
`/etc/init.d/zramswap` (LSB), que chama `/usr/sbin/zramswap start` lendo
`/etc/default/zramswap`. O `devuan-mobile-ai setup`:

1. grava `/etc/default/zramswap` com `ALGO=lz4`, `SIZE=2048`, `PRIORITY=100`
   (comentando/removendo `PERCENT`, que tem precedência);
2. ativa na hora com `sudo /usr/sbin/zramswap start`;
3. habilita no boot com `sudo update-rc.d zramswap defaults`.

**Importante (estado real do kernel do cebu em 29/12/2026):** o kernel
`7.4.0-rc6` atual foi compilado com `# CONFIG_ZRAM is not set` e o rootfs não
tem `/lib/modules`, então `/usr/sbin/zramswap start` falha com
`modprobe: FATAL: Module zram not found`. Diante disso o `setup` **não ativa
o zramswap no boot** e cria/ativa automaticamente o fallback:

- `/swapfile` de 2 GiB (modo 600), `swapon -p 10`, com a linha
  `/swapfile none swap sw 0 0` em `/etc/fstab` (o `checkroot.sh`/`mountall.sh`
  do SysV roda `swapon -a` no boot).
- É swap em eMMC (mais lento e com desgaste), mas suficiente para o
  `qwen2.5-1.5b` Q4 com o Phosh aberto; foi o que ficou ativo no aparelho.
- Para ter zram de verdade no futuro: acrescentar `CONFIG_ZRAM=y`,
  `CONFIG_ZRAM_BACKEND_LZ4=y` e `CONFIG_ZRAM_DEF_COMP_LZ4=y` (nomes conferidos
  no `drivers/block/zram/Kconfig` desta árvore 7.4-next; `ZRAM` seleciona o
  `ZSMALLOC`) em `boards/kernel-configs/cebu.fragment`, recompilar o kernel,
  atualizar o `zram-tools` e rodar `setup` de novo (ele volta a preferir o
  zram). O init `/etc/init.d/zramswap` do overlay já está pronto para esse dia.

Conferir:

```sh
cat /proc/swaps          # /dev/zram0 (zram) ou /swapfile (fallback)
devuan-mobile-ai status  # mostra "swap: zram ..." e/ou "disco ..."
```

Se o `setup` for rodado com um zram já ativo de outro tamanho, ele **não**
desliga o swap em uso; o `SIZE=2048` passa a valer no próximo boot. Não rode
`zramswap stop/restart` com o `llama-server` em uso (dá para faltar memória).

## 6. Interface web, atalho no Phosh e PWA/Epiphany

- **Atalho no grid**: **IA local (llama.cpp)** (ícone `applications-science`,
  `usr/share/applications/devuan-mobile-ai.desktop`). O `Exec` é
  `/usr/local/bin/devuan-mobile-ai web`: se o servidor estiver parado, ele
  sobe (mostrando a espera de carga) e depois abre `http://127.0.0.1:8080`.
- **Navegador**: o `web` prefere o **Epiphany em modo aplicativo**, com perfil
  isolado em
  `~/.local/share/devuan-mobile-webapps/org.gnome.Epiphany.WebApp_devuan-mobile-ai`
  (cria o marcador `.app`, mesma convenção do helper de PWA). O `web` também
  cria um launcher **oculto** (`NoDisplay=true`) com o nome do app-id em
  `~/.local/share/applications/org.gnome.Epiphany.WebApp_devuan-mobile-ai.desktop`
  (e cópia em `xdg-desktop-portal/applications/`) para o Phosh encontrar a
  janela sem duplicar o ícone visível nem logar `Could not find application
  for app-id`; ele aparece em `devuan-mobile-webapp list` como `devuan-mobile-ai`.
  Se o Epiphany não existir, cai para `xdg-open` (navegador padrão) e depois
  `firefox-esr`. Sem sessão gráfica (`WAYLAND_DISPLAY`/`DISPLAY` vazios, ex.:
  SSH), ele só imprime a URL.
- **Terminal**: `devuan-mobile-ai web` faz o mesmo; `web --no-start` só abre o
  navegador se o servidor já estiver rodando. `start` + abrir
  `http://127.0.0.1:8080` manualmente também funciona.
- **API**: o `llama-server` serve a interface web em `/` e uma API compatível
  com OpenAI em `/v1` (`/v1/models`, `/v1/chat/completions`), além de
  `/health`. Exemplo:
  ```sh
  curl -s http://127.0.0.1:8080/v1/chat/completions \
      -H 'Content-Type: application/json' \
      -d '{"messages":[{"role":"user","content":"Oi"}],"max_tokens":64}'
  ```
- **PWA opcional pelo helper**: se quiser um ícone de site separado, crie com
  `devuan-mobile-webapp add ia-local http://127.0.0.1:8080/ "IA local (llama.cpp)" applications-science`.
  Atenção: o PWA só abre a URL — **não** inicia o servidor; rode
  `devuan-mobile-ai start` antes (ou prefira o atalho já incluído, que faz
  tudo). Podem aparecer dois ícones no grid.
- **Acesso do Mac por SSH (opcional)**: com o servidor rodando no celular,
  `ssh -L 8080:127.0.0.1:8080 devuan@<ip-do-celular>` deixa a interface
  acessível em `http://127.0.0.1:8080` no navegador do Mac.
- **Segurança**: o servidor escuta só em `127.0.0.1` e **não tem senha** (como
  qualquer serviço local). Não troque `HOST` para `0.0.0.0` em rede Wi-Fi
  compartilhada; para outros aparelhos, prefira o Ollama no Mac.

## 7. Ollama no Mac para modelos grandes (alternativa)

Modelos 7B/8B+ (Q4 com 4–6 GB) não cabem nos 4 GB do celular. Para esses, rode
o **Ollama no Mac** e use o celular só como cliente (navegador), o que também
economiza bateria e evita esquentar o aparelho:

1. No Mac, instale o Ollama e baixe um modelo:
   `ollama pull qwen2.5:7b` (ou `llama3.1:8b`, `gemma3:4b`, etc.).
2. Por padrão o Ollama escuta só em `127.0.0.1:11434`. Para a rede local:
   `launchctl setenv OLLAMA_HOST 0.0.0.0:11434` e reinicie o app Ollama (ou
   rode `OLLAMA_HOST=0.0.0.0:11434 ollama serve`). Veja o IP do Mac com
   `ipconfig getifaddr en0` (ex.: `192.168.1.50`); o firewall do macOS pode
   pedir para permitir conexões de entrada.
3. No celular (mesma Wi-Fi), teste no navegador/terminal:
   `curl http://192.168.1.50:11434/api/tags`. A API compatível com OpenAI
   fica em `http://192.168.1.50:11434/v1` — use qualquer cliente que aceite
   base URL própria (ex.: Open WebUI ou similar) para ter uma interface de
   chat no celular.
4. **Não exponha** o Ollama na internet (sem TLS/senha por padrão); use só
   em rede doméstica confiável. O `llama-server` do celular continua em
   `127.0.0.1` — não precisa (nem deve) mudar.

## 8. Temperatura, bateria e suspensão

- **Inferência esquenta**: o `llama-server` usa 6 threads nas A73/A53; em
  uso contínuo é normal o SoC ficar quente e o aparelho reduzir a frequência
  (throttling), deixando a geração mais lenta. Para uso longo, use na tomada
  e/ou `THREADS=4`. O `devuan-mobile-ai status` mostra a maior temperatura
  dos sensores térmicos (`/sys/class/thermal/thermal_zone*/temp`).
- **Bateria**: gerar texto em 6 núcleos consome bastante; o `setup` e o
  primeiro `update` (compilação) também. Evite rodar durante chamadas ou com
  bateria baixa.
- **Suspensão automática** (`devuan-mobile-autosuspend`, não alterado): sem
  toques na tela, ela apaga a tela em 60 s e suspende o aparelho após 180 s
  na bateria (900 s na tomada), pausando só quando há áudio tocando. Ela não
  sabe que o modelo está gerando: durante uma resposta longa com a tela
  apagada o aparelho pode suspender e a resposta para. Toque na tela de vez
  em quando ou use na tomada/interagindo. Para uso normal, inicie o servidor
  só quando for conversar e pare depois.

## 9. Inicialização no boot (decisão)

**O servidor de IA não sobe no boot** e **não** existe
`/etc/init.d/devuan-mobile-ai`. Motivo: carregar o modelo consome ~1–1,5 GiB
logo no boot, atrasa a sessão Phosh e gasta bateria sem ninguém ter pedido IA.
O modelo é iniciado sob demanda pelo atalho **IA local (llama.cpp)** (`web`),
por `devuan-mobile-ai start` ou por `devuan-mobile-ai web`.

O que **sobe no boot** é só o swap (leve e útil para o sistema todo): o
`/etc/init.d/zramswap` quando o kernel suporta zram, ou nada além do
`swapon -a` do `/etc/fstab` lendo `/swapfile` no kernel atual (sem
`CONFIG_ZRAM`), conforme a seção 5.

Se mesmo assim quiser autostart, crie um init LSB próprio (fora deste stack)
que chame `start-stop-daemon --start --chuid devuan --exec
/usr/local/bin/devuan-mobile-ai -- start` (dando tempo de rede/sessão) e
habilite com `sudo update-rc.d devuan-mobile-ai defaults`; não recomendado
pelos motivos acima.

## 10. Solução de problemas

- **`setup` reclama de dependências**: rode `devuan-mobile-ai setup
  --install-deps` ou o `sudo apt-get install` indicado.
- **Download falhou**: o script mostra a URL e o `.part`; rode `setup` de
  novo (retoma) ou baixe em outro computador e copie o `.gguf` para
  `/home/devuan/models/` com o nome da tabela. Confira Wi-Fi/DNS e espaço
  (`df -h /home/devuan`). Se o modelo principal falhar, o fallback
  `smollm2-360m` é baixado automaticamente e vira o ativo; depois tente
  `devuan-mobile-ai model qwen2.5-1.5b`.
- **"existe mas não parece um GGUF completo"**: há um arquivo inválido no
  caminho; o script não apaga nada. Verifique/mova o arquivo e rode
  `devuan-mobile-ai model <nome>` de novo.
- **`llama-server` encerrou durante a inicialização**: veja
  `devuan-mobile-ai logs` (ou `tail -50 /run/devuan-mobile/llama-server.log`).
  Causas comuns: `.gguf` incompleto, porta 8080 ocupada
  (`ss -ltnp | grep 8080`) ou falta de memória (`dmesg | tail`). Para trocar a
  porta, ajuste `PORT=` no config e rode `start`.
- **Lento ou muito quente**: use um modelo menor (`model qwen2.5-0.5b` ou
  `smollm2-360m`), baixe `THREADS` para 4, feche Firefox/Flatpak/abas
  pesadas e pare o servidor quando não estiver usando.
- **Interface web não abre**: confirme `devuan-mobile-ai status` e
  `curl http://127.0.0.1:8080/health`; se o `web` foi chamado por SSH, use o
  túnel `ssh -L 8080:127.0.0.1:8080` ou abra no próprio celular. Na primeira
  vez o `web` espera o `/health` antes de abrir o navegador; se o Epiphany
  abrir antes da hora, recarregue.
- **swap não ativo depois de reiniciar**: `cat /proc/swaps`. No kernel atual
  (sem zram) o esperado é `/swapfile` (linha em `/etc/fstab`, ativada pelo
  `swapon -a`); se faltar, rode `devuan-mobile-ai setup` de novo ou
  `sudo swapon /swapfile`. Se o kernel tiver zram, o esperado é `/dev/zram0`
  (`ls /etc/rc2.d/S*zramswap`; `sudo /etc/init.d/zramswap start`).
- **`update` falha no `git pull`**: há alterações locais ou falta rede; o
  script não descarta nada. Veja `git -C /home/devuan/llama.cpp status`; se o
  build quebrou após atualizar, rode `devuan-mobile-ai setup --rebuild`.
- **Compilação falhou (provável falta de RAM com 8 jobs)**: use
  `DEVUAN_AI_JOBS=4 devuan-mobile-ai setup --rebuild` (ou
  `DEVUAN_AI_JOBS=4 devuan-mobile-ai update`); o build continua do ponto em
  que parou.

## 11. Referências

- llama.cpp: <https://github.com/ggml-org/llama.cpp>
- Modelos (Hugging Face, `bartowski`):
  <https://huggingface.co/bartowski/Qwen2.5-1.5B-Instruct-GGUF>,
  <https://huggingface.co/bartowski/Qwen2.5-0.5B-Instruct-GGUF>,
  <https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF>,
  <https://huggingface.co/bartowski/SmolLM2-360M-Instruct-GGUF>,
  <https://huggingface.co/bartowski/Qwen2.5-3B-Instruct-GGUF>
- zram-tools: <https://github.com/highvoltage/zram-tools> (config em
  `/etc/default/zramswap`)
- Ollama: <https://ollama.com> e variável `OLLAMA_HOST`
