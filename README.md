# Playzulo PoC (`ipei_test_game`)

Prova de conceito em Flutter que **baixa um jogo HTML5, instala no aparelho e o roda dentro de uma WebView**, servido por um servidor local. Depois de baixado, o jogo funciona sem internet.

Hoje o app tem um único jogo, **Memória dos Bichinhos** (`memoria-dos-bichinhos`). Questionário e trilha de jogos ainda não foram implementados (veja [Pendências](#11-pendências-e-limitações)).

## 1. O que o app faz

- Tela inicial com o jogo, botão **Jogar** e o último resultado concluído (tempo, acertos e erros).
- Download com barra de progresso, verificação de tamanho e SHA-256 e extração segura do `.zip`.
- Atualização automática quando a versão do catálogo é diferente da instalada.
- Funcionamento offline para o jogo já instalado.
- Recebimento e armazenamento local dos resultados enviados pelo jogo.
- Janela **"Partida concluída!"** com tempo, acertos, erros e aproveitamento.
- Tela de logs (ícone de inseto na tela do jogo), com [Talker](https://pub.dev/packages/talker_flutter).

```text
Toca em "Jogar"
      │
Instalado e atualizado? ── sim ─────────────────────────► abre
      │ não
      └─► baixa ─► confere ─► extrai ─► instala ─────────► abre
                                                            │
                                    WebView ◄─ servidor local 127.0.0.1:8787
                                                            │
                                    resultado do jogo ─► salvo no aparelho
```

## 2. Como rodar

Requisitos: Flutter com Dart `^3.13.7` e um aparelho ou emulador. O alvo é Android e iOS; só a configuração de rede dessas duas plataformas foi preparada. O app usa `dart:io`, então não roda na web.

1. Crie o arquivo `.env` na raiz do projeto a partir do `.env.example` (`cp .env.example .env`). Ele é obrigatório, pois está declarado como asset no `pubspec.yaml`:

   ```text
   CATALOG_URL=http://10.0.2.2:8000/catalog.json
   ```
   Se a variável estiver vazia ou ausente, o app usa o endereço acima.
Este endereço e de uma pasta local onde contem um .json com essas informações, simula o back; 
2. Instale as dependências e rode:

   ```bash
   flutter pub get
   flutter run
   ```

| Onde o app roda | Endereço do catálogo local (ajuste a porta) |
|---|---|
| Emulador Android | `http://10.0.2.2:8000/catalog.json` |
| Celular na mesma rede | `http://IP_DO_COMPUTADOR:8000/catalog.json` |

No Android, HTTP sem TLS para outros endereços é liberado **somente em debug**. Nos demais modos, só `127.0.0.1` aceita HTTP, então o catálogo precisa estar em HTTPS.

## 3. Catálogo de jogos

O catálogo é uma **lista JSON**. Todos os campos abaixo são obrigatórios:

```json
[
  {
    "id": "memoria-dos-bichinhos",
    "version": 2,
    "url": "https://.../memoria-dos-bichinhos_v2.zip",
    "sha256": "...",
    "sizeBytes": 1500000,
    "tags": ["memoria", "3-5"]
  }
]
```

O `.zip` precisa ter um `index.html` na raiz (Enquanto não temos o back real dos jogos). O campo `tags` é lido, mas ainda não é usado.

## 4. Fluxo ao tocar em "Jogar"

1. Verifica se há uma versão instalada com `index.html`.
2. Busca o catálogo (limite de 10 s) e o salva em cache. Se falhar, usa o último salvo.
3. Se a versão instalada é a do catálogo, ou se o jogo não está no catálogo, abre a versão instalada.
4. Senão, baixa o zip para a pasta temporária.
5. Confere `sizeBytes` e `sha256`.
6. Extrai em pasta temporária, bloqueando caminhos fora dela (*zip slip*), e exige `index.html`.
7. Move para `<suporte do app>/games/<id>/v<versão>`, registra a instalação e apaga a versão antiga.
8. Sobe o servidor em `127.0.0.1:8787` com `Cache-Control: no-store` e abre a WebView.
9. Ao sair, para o servidor.

| Situação | Comportamento |
|---|---|
| Sem catálogo (nem em cache) e jogo não instalado | Mensagem de falta de conexão e botão **Tentar novamente** |
| Download, verificação ou extração falhou | Apaga os temporários, mostra o erro e permite tentar de novo |
| Atualização falhou | Abre a versão antiga e mostra um aviso na tela do jogo |

### Arquivos salvos no aparelho

Todos ficam na pasta de suporte do app.

| Arquivo | Conteúdo |
|---|---|
| `catalog_cache.json` | Último catálogo obtido |
| `installed_games.json` | Jogos instalados, versão e caminho |
| `game_results.json` | Histórico de resultados (máximo de 500) |
| `games/` | Arquivos dos jogos |

## 5. Integração com o jogo

### Jogo → app: `gameResult`

O jogo envia o resultado pelo handler JavaScript:

```js
window.flutter_inappwebview.callHandler('gameResult', {
  schemaVersion: 1,
  sessionId: '1795824227690-95679',
  gameId: 'memoria-dos-bichinhos',
  status: 'completed', // ou 'in_progress'
  durationMs: 94000,
  score: 80,           // percentual de acertos; pode ser null
  hits: 41,
  mistakes: 10,
  levelsCompleted: 10,
});
```

O handler não devolve resposta ao jogo. Regras do app:

- Payload inválido é ignorado e registrado no log.
- Há um registro por `sessionId`, atualizado a cada mensagem.
- Uma sessão `completed` não volta para `in_progress`.
- Um `in_progress` com duração menor que a já salva é ignorado.
- Só `completed` abre a janela de resultado (**Continuar** ou **Sair**).

### App → jogo: `window.playzuloFinish()`

O botão **Concluir** chama `window.playzuloFinish()`. O jogo deve responder enviando um `gameResult` com `status: 'completed'`. Se a sessão já foi concluída, o botão apenas sai do jogo.

Se o jogo não responder em 2 s (ou não definir essa função), o app sai do jogo.

## 6. Arquitetura

Clean Architecture + Hexagonal (Ports & Adapters).

```text
ui ──► core/ports/in ◄── core/services ──► core/ports/out ◄── infra
```

```text
lib/
├── core/
│   ├── di/         app_di.dart (montagem das dependências)
│   ├── logging/    app_logger.dart (Talker)
│   ├── models/     GameCatalogEntry, InstalledGame, GameResult, eventos de abertura
│   ├── ports/in/   PlayGamePort, RecordGameResultPort
│   ├── ports/out/  catálogo, download, armazenamento, resultados, servidor local
│   └── services/   PlayGameService, RecordGameResultService
├── infra/
│   ├── config/     AppConfig (.env)
│   ├── http/       catálogo remoto e download
│   ├── server/     servidor local (shelf)
│   └── storage/    cache do catálogo, jogos instalados, resultados
├── ui/
│   ├── pages/      HomePage, GameWebViewPage
│   └── widgets/    janela de resultado
└── main.dart
```

Duas exceções à regra de dependências existem hoje: `core/di` importa `infra`, e `core/logging` usa `talker_flutter`.

## 7. Pacotes principais

| Uso | Pacote |
|---|---|
| WebView e comunicação com o jogo | `flutter_inappwebview` |
| Servidor local | `shelf`, `shelf_static` |
| Catálogo e download | `http` |
| Hash e zip | `crypto`, `archive` |
| Pastas do app | `path_provider`, `path` |
| Configuração | `flutter_dotenv` |
| Logs | `talker_flutter` |
| Igualdade de modelos | `equatable` |

## 8. Testes

```bash
dart format .
flutter analyze
flutter test
```

| Arquivo | O que cobre |
|---|---|
| `test/play_game_service_test.dart` | Instalação e reutilização, SHA-256 inválido, *zip slip*, offline sem instalação, falha de atualização, servidor local |
| `test/game_result_test.dart` | Validação do payload e regras de gravação dos resultados |
| `test/widget_test.dart` | Tela inicial |

O teste do servidor local usa a porta `8787`, que precisa estar livre.

**Teste manual em aparelho:** baixar o jogo, fechar o app, ativar o modo avião, reabrir e jogar; interromper um download e tentar de novo; conferir se o último resultado continua salvo.

## 9. Segurança

- Carregue apenas jogos seus ou revisados. **A navegação da WebView para fora do `localhost` ainda não é bloqueada.**
- O `sha256` confirma que o zip corresponde ao catálogo, mas não prova quem o publicou. Use HTTPS e proteja o acesso de escrita à origem dos jogos.
- O `gameId` recebido não é comparado com o do jogo aberto.

## 11. Pendências e limitações

**Planejado, ainda não implementado**

- [ ] Questionário que pontua *tags* do usuário.
- [ ] Trilha de jogos ordenada por essas tags.
- [ ] Lista de jogos vinda do catálogo (hoje o `id` é fixo no código).
- [ ] Campo `title` no catálogo (hoje o título é fixo nas telas).
- [ ] Download antecipado dos próximos jogos.
- [ ] Critério de conclusão para jogos de brincadeira livre.
- [ ] Hospedagem dos jogos em storage com CDN.

**Limitações conhecidas**

- [ ] Bloquear navegação externa na WebView.
- [ ] Conferir o `gameId` do resultado.
- [ ] Marcar como abandonada a sessão fechada antes de concluir.
- [ ] Mensagem específica para jogo ausente do catálogo e não instalado (hoje aparece a de falta de conexão).
- [ ] Validar o app no iOS.
