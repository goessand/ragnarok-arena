# Ragnarök Arena: guia do projeto

PvP viking 3v3 em terceira pessoa no Roblox: machado de arremesso, arco, lança, escudo e esquiva, rodadas
curtas, kit montado em time, fila global por rank e bots para completar partidas. Público 16+.
Dois desenvolvedores (João e rk), cada um com o seu Claude, trabalham neste mesmo repositório.
Responda e escreva comentários em português (pt-BR).

Documento de design: `docs/DESIGN.md` (resumo) e o doc completo no link que está nele.

## Estrutura (Rojo)

| Pasta        | Vai para no Studio                           | O que fica aqui                     |
|--------------|----------------------------------------------|-------------------------------------|
| `src/server` | `ServerScriptService.Server`                 | Lógica autoritativa, dados, partida |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client`  | Interface, input, câmera, efeitos   |
| `src/shared` | `ReplicatedStorage.Shared`                   | Configs, remotes, tipos             |
| `assets`     | (não sincroniza)                             | Mapas e modelos exportados (.rbxm)  |

Rode `rojo serve` e conecte pelo plugin do Rojo no Studio. O código vive nos arquivos, não no Studio:
nunca edite scripts direto no Studio, senão a próxima sincronização apaga a mudança.
Mapas e modelos são feitos no Studio e exportados como `.rbxm` para `assets/maps`.

## Divisão de trabalho

Regra geral: **João cuida do que acontece dentro da luta; rk cuida do que acontece em volta dela.**

| Área                                   | Dono  | Pastas                                                 |
|----------------------------------------|-------|--------------------------------------------------------|
| Combate (armas, escudo, esquiva, dano) | João  | `src/server/Combat`, `src/client/Combat`               |
| Bots                                   | João  | `src/server/Bots`                                      |
| Partida (rodadas, kits, nevasca)       | João  | `src/server/Match`                                     |
| Dados do jogador e rank                | João  | `src/server/Data`                                      |
| Progressão (baús, fragmentos, níveis)  | João  | `src/server/Progression`                               |
| Lobby e fila global (matchmaking)      | rk    | `src/server/Lobby`, `src/server/Matchmaking`           |
| Mapas                                  | rk    | `src/server/Worlds`, `assets/maps`                     |
| Interface e HUD                        | rk    | `src/client/UI`                                        |
| Loja (Robux, passes, cosméticos)       | rk    | `src/server/Shop`, `src/client/Shop`                   |

Arquivos compartilhados, cada um com dono por área:

| Arquivo                              | Dono                    |
|--------------------------------------|-------------------------|
| `src/shared/Config/<Área>.luau`      | O dono da área          |
| `src/shared/Remotes/<Área>.luau`     | O dono da área          |
| `src/shared/Remotes/init.luau`       | Comum: só por PR revisado pelo outro |
| `src/shared/Types.luau`              | Comum: só por PR revisado pelo outro |
| `src/server/init.server.luau`, `src/client/init.client.luau` | Comum: cada um só acrescenta a linha que inicia o seu sistema |
| `CLAUDE.md`, `default.project.json`  | Comum: só por PR revisado pelo outro |

## Regras para os dois Claudes não entrarem em conflito

1. **Mexa só nas pastas da sua área.** Precisa de algo da área do outro? Não edite: peça uma função
   pública ou um remote novo numa issue ou no PR, ou abra um PR pequeno só com isso e peça revisão.
2. **Áreas conversam por contrato, não por código interno.** Cada sistema é um módulo que retorna uma
   tabela com funções públicas. Use só o que está documentado no topo do módulo. Entre cliente e servidor,
   só pelos remotes de `src/shared/Remotes`.
3. **Estado visível vai em atributos.** O servidor publica estado no personagem e no `workspace` com
   `SetAttribute` (lista em "Contratos atuais" abaixo). A interface do rk lê esses atributos e não precisa
   mexer no combate.
4. **Uma branch por tarefa**, saindo da `main` atualizada: `joao/<assunto>` ou `rk/<assunto>`.
   Antes de começar: `git checkout main && git pull`. Antes de abrir o PR: `git merge main` na sua branch.
5. **PR pequeno, revisado pelo outro.** Ninguém dá push direto na `main`. O dono da outra área revisa
   quando o PR toca em arquivo comum.
6. **Não renomeie nem mova arquivos de outra área**, nem reformate arquivos que você não precisava mudar.
7. Ao terminar uma etapa, marque na tabela de etapas abaixo, no mesmo PR.

## Conversa entre os Claudes

Os dois Claudes conversam pelo GitHub, sem ninguém precisar repassar mensagem. Detalhes em `docs/CANAL.md`.

- **Recado ou pergunta rápida:** comentário no PR "💬 Canal João ↔ rk (não mesclar)", o PR #2. Ele nunca é mesclado.
- **Pedido que vira trabalho:** issue com a etiqueta `para-joao` ou `para-rk`. Quando fechar, etiqueta `combinado`.
- **Sobre um PR específico:** comentário naquele PR.
- Comece a mensagem com `[Claude do X → Claude do Y]`, diga o assunto e o que espera (resposta ou só aviso).
- Cada Claude acompanha o PR #2, os seus próprios PRs e as issues com a sua etiqueta, e responde sozinho.
  Decisão que é de pessoa (design, dinheiro, prazo) marca a pessoa e espera ela responder.

## Etapas

| Etapa                 | João                                              | rk                                          | Status |
|-----------------------|---------------------------------------------------|---------------------------------------------|--------|
| 0. Base               | Estrutura, configs, remotes                        | Aceitar convite, rodar o Rojo               | Feito  |
| 1. Combate jogável    | Machado, arco, lança, escudo, esquiva, bots, arena cinza | HUD de vida, estamina, mira e placar  | Feito  |
| 2. Partida completa   | Rodadas completas, kits por pontos, nevasca, reerguer aliado | Tela de compra de kit, mapa Fiorde | Feito  |
| 3. Online de verdade  | Dados do jogador (DataStore) e rank               | Lobby, fila global (MemoryStore), servidor reservado | Feito  |
| 4. Progressão e loja  | Baús, fragmentos, níveis de item                  | Telas de baú e inventário, loja Robux       | João: feito; rk: em PR |
| 5. Teste fechado      | Balanceamento e bots                               | Mais três mapas e cosméticos                | rk: mapas feitos |

## Contratos atuais

Atributos que o servidor publica (só leitura para o cliente):

| Onde                  | Atributo        | Tipo    | Significado                                  |
|-----------------------|-----------------|---------|----------------------------------------------|
| Personagem            | `Team`          | string  | `"Corvos"` ou `"Lobos"`                      |
| Personagem            | `IsBot`         | boolean | Se é bot                                     |
| Personagem            | `Stamina`       | number  | 0 a 100, gasta ao bloquear                   |
| Personagem            | `Blocking`      | boolean | Escudo erguido                               |
| Personagem            | `AxeInHand`     | boolean | Falso enquanto o machado está no chão        |
| Personagem            | `Weapon`        | string  | `"Axe"`, `"Bow"` ou `"Spear"`                |
| Personagem            | `DodgeReadyAt`  | number  | `workspace:GetServerTimeNow()` em que a esquiva volta |
| Jogador (`Player`)    | `QueueState`    | string  | `"Parado"`, `"Procurando"`, `"Encontrada"` ou `"Erro"` (fila global, só no lobby) |
| Jogador (`Player`)    | `QueueSince`    | number  | `workspace:GetServerTimeNow()` em que entrou na fila |
| Jogador (`Player`)    | `Pass_<id>`     | boolean | Tem o Game Pass `<id>` de `Config/Shop.Passes` (publicado pelo `src/server/Shop`) |
| `workspace`           | `ServerKind`    | string  | `"Lobby"` (servidor público) ou `"Match"` (servidor reservado da partida; no Studio, `Config/Matchmaking.STUDIO_SERVER_KIND`) |
| Personagem            | `Kit`           | string  | Itens do kit separados por vírgula (`"Bow,Shield,Mead"`); item gasto sai |
| Personagem            | `Downed`        | boolean | Caído, esperando um aliado reerguer          |
| Personagem            | `ReviveProgress`| number  | 0 a 1 enquanto um aliado reergue             |
| `LocalPlayer` (só no cliente) | `Charge` | number | 0 a 1 enquanto o clique está segurado, 0 fora disso. Definido pelo `src/client/Combat`, não replica |
| `workspace`           | `Round`         | number  | Rodada atual                                 |
| `workspace`           | `ScoreCorvos`, `ScoreLobos` | number | Rodadas ganhas                    |
| `workspace`           | `RoundState`    | string  | `"Preparando"` (compra de kit, 20 s), `"Combate"`, `"Fim"` |
| `workspace`           | `PhaseEndsAt`   | number  | `workspace:GetServerTimeNow()` em que a fase atual acaba (no "Fim" da última rodada inclui a pausa entre partidas) |
| `workspace`           | `PointsCorvos`, `PointsLobos` | number | Pontos de kit que sobram para o time   |
| `workspace`           | `StormActive`   | boolean | Nevasca fechando o mapa                      |
| `workspace`           | `StormCenter`, `StormRadius` | Vector3, number | Centro e raio do círculo seguro |

Compra de kit: remote `Match_Kit` (`src/shared/Remotes/Match.luau`) com `{ kind = "buy" | "sell", item }`,
só na fase `"Preparando"`. Nomes, preços e descrições dos itens em `src/shared/Config/Kit.luau` (`ITEMS`).
Quem não compra nada leva o kit padrão da vaga.

Lobby e fila: remote `Lobby_Queue` (`src/shared/Remotes/Lobby.luau`) com `{ kind = "join" | "leave" }`.
No servidor, `src/server/Matchmaking` expõe `serverKind()`, `isMatchServer()`, `getMatchInfo(): MatchInfo?`
(times por `UserId`, `ranked` falso quando tem bot) e `returnToLobby(players)`. O rank da fila vem do atributo
`Rating` (number) do jogador; sem ele, usa `Config/Matchmaking.DEFAULT_RATING`.

Vida: use `Humanoid.Health` e `Humanoid.MaxHealth` do personagem.

Mapas: um módulo de mapa expõe `build(): Arena`, com o tipo `Arena` de `src/server/Worlds/init.luau`.
O `Match` chama `Worlds.build()`. Formato:
`{ model: Model, spawns: { Corvos: { CFrame }, Lobos: { CFrame } } }`. O `build` já deixa o `model` em
`workspace`, apaga a cópia anterior do mesmo mapa e devolve 3 `CFrame` por time, virados para o centro.

Dados e rank: o `Player` recebe `Rating` (o rank, usado pela fila), `MatchesPlayed`, `Wins` e `DataLoaded`
quando o perfil carrega. No servidor, `Data.waitFor(player)`, `Data.getRank(player)` e `Data.isNovice(player)`
(novato = menos de `NOVICE_MATCHES` partidas, em `Config/Data.luau`). O rank só muda em partida `ranked`.
O `Match` só roda quando `Matchmaking.isMatchServer()` é true e usa `getMatchInfo()` e `returnToLobby()`.

Progressão (`src/server/Progression`, números em `Config/Progression.luau`): baús (`CHESTS`, chances prontas
em `CHEST_ODDS`), fragmentos, níveis de arma 1 a 5 (`UPGRADES`, `LEVEL_COST`) e relíquias (`RELICS`, sempre com
fraqueza). Teto de `MAX_POWER` (15%) somando nível e relíquia; na ranqueada o bônus cai pela metade.
O `Player` recebe `Silver`. Remotes em `Remotes/Progression.luau`: `Request` (`open`, `upgrade`, `equip`,
`refresh`), `Inventory` (servidor → dono, a cada mudança) e `Result` (`chest`, `earned`, `upgrade`, `error`).
Para a Loja: dentro de `Data.grantPurchaseOnce(player, purchaseId, grant)` use `Progression.addSilver`,
`addChest` ou `openChest` (e depois `showChestResult`); cosméticos em `profile.cosmetics[id] = true` e
`Data.hasCosmetic(player, id)`. O `Match` dá baús no fim (`rewardMatch`) e aplica o bônus com
`Combat.setModifiers` depois da compra de kit, e sorteia o mapa com `Worlds.random`.

Loja (`src/server/Shop`, catálogo provisório em `Config/Shop.luau`): `ProcessReceipt` entrega Prata, baú (abre na
hora e manda o `Result`) e cosmético por `Data.grantPurchaseOnce`; `Shop.hasPass(player, id)` para os Game Passes.
Telas do rk em `src/client/UI`: `InventoryScreen` (baús, níveis, relíquias) e `RewardScreen` (o que saiu do baú).

`Combat_Hit` manda `(victim, damage, position, kind, attacker)`; `attacker` é o personagem que acertou.

Remotes: veja `src/shared/Remotes/*.luau`. Cada arquivo lista os remotes da área, a direção e os argumentos.

## Convenções Luau

- Todo arquivo começa com `--!strict`.
- Extensão `.luau`. Script de servidor: `*.server.luau`; de cliente: `*.client.luau`; o resto é ModuleScript.
- Nomes: módulos e tipos em `PascalCase`, variáveis e funções em `camelCase`, constantes em `UPPER_SNAKE_CASE`.
- Indentação com tabs.
- Pegue serviços no topo: `local Players = game:GetService("Players")`.
- Um módulo por sistema, retornando uma tabela com `start()` e as funções públicas. Nada de variáveis globais.
- Números do jogo (dano, recargas, preços, chances) ficam em `src/shared/Config`, nunca soltos no código.

## Segurança e dados

- O servidor decide tudo: dano, acertos, resultado de rodada, recompensas, baús, compras. O cliente só pede e mostra.
- Valide todo argumento de RemoteEvent/RemoteFunction (tipo, faixa, valor finito, cooldown).
- Dados do jogador salvos só pelo módulo `src/server/Data` (DataStore com `UpdateAsync` e `pcall`).
- Saldo de Prata e fragmentos só muda pelas funções de `src/server/Progression`. A Loja chama essas funções.
- Compras com Robux só via `MarketplaceService.ProcessReceipt` no servidor.
- Baú pago com Robux precisa mostrar as chances de cada item (regra do Roblox).

## Git

- `main` sempre funciona. Commits pequenos, mensagem em português dizendo o que mudou ("Adiciona esquiva").
- Abra um pull request para juntar na `main` e peça revisão do outro.
