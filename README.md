# TallyBlox Connect (`lite-1.0.0`)

Conector **100% aberto, auditável e somente leitura** para o piloto **TallyBlox Lite** no Roblox.

## Garantias Técnicas e de Segurança

- **1 único `Script` em `ServerScriptService`** (`src/TallyBloxConnect.server.luau`): sem `LocalScript`, sem `RemoteEvent`, sem pastas extras.
- **Zero caixa-preta:** sem ofuscação, sem `require(assetId)` externo, sem `loadstring`, sem `getfenv`/`setfenv`, sem `InsertService`.
- **Somente leitura:** nunca cria, altera ou destrói instâncias do jogo (`workspace`, `ReplicatedStorage`, `StarterGui`, `DataStoreService`) e **nunca toca em `MarketplaceService.ProcessReceipt`**.
- **Zero dados pessoais sensíveis:** não coleta `player.Name`, `DisplayName`, chat, inventário, `TeleportData`, `LaunchData` ou coordenadas `Vector3`.
- **Orçamento rígido de rede:** agrupa eventos em lotes a cada **45s** (máx. 100 eventos/lote, fila limitada a 300 eventos) para `https://tally.lgvssolutions.com/v1/ingest/batch`, com `BindToClose` (teto de 2s) e *circuit breaker* automático (pausa de 5 min após 3 falhas seguidas).

## Eventos Coletados (Catálogo Fechado de 6 Eventos)

1. `server_heartbeat` — `#Players:GetPlayers()` e `is_closing`
2. `session_start` — `AccountAge`, `LocaleId`, país (`pcall`), `FollowUserId`, `GetJoinData()` (`pcall`)
3. `session_end` — duração da sessão e motivo (`player_removing` / `server_closing`)
4. `player_died` — `Humanoid.Died` (`seconds_since_join`, `death_index_in_session`)
5. `prompt_triggered` — `ProximityPromptService.PromptTriggered` (até 80 chars por campo)
6. `gamepass_prompt_finished` — `PromptGamePassPurchaseFinished` + `GetProductInfo` em cache + deduplicação de cancelamentos repetidos

## Instalação (até 5 minutos)

1. Crie sua conta e cadastre seu jogo em [https://tally.lgvssolutions.com](https://tally.lgvssolutions.com).
2. Copie o script já preenchido com sua `API_KEY` e cole em `ServerScriptService` como um `Script`.
3. Em `Game Settings > Security`, habilite **Allow HTTP Requests**.
4. Teste no Studio (modo preview aceita `game.GameId == 0`) ou publique no Roblox.
