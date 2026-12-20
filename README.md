# TallyBlox Connect (`lite-1.0.0`)

Conector **100% aberto, auditável e somente leitura por padrão** para o piloto **TallyBlox Lite** no Roblox.

## Garantias Técnicas e de Segurança

- **1 único `Script` em `ServerScriptService`** (`src/TallyBloxConnect.server.luau`): sem `LocalScript`, sem `RemoteEvent`, sem pastas extras (só com as variáveis ao vivo ligadas existe uma `Configuration` em `ServerStorage`).
- **Zero caixa-preta:** sem ofuscação, sem `require(assetId)` externo, sem `loadstring`, sem `getfenv`/`setfenv`, sem `InsertService`.
- **Somente leitura por padrão:** nunca cria, altera ou destrói instâncias do jogo (`workspace`, `ReplicatedStorage`, `StarterGui`, `DataStoreService`) e **nunca toca em `MarketplaceService.ProcessReceipt`**. A única exceção é `ServerStorage.TallyBloxConfig`, criada e atualizada apenas com `CONFIG_AO_VIVO = true`.
- **Zero dados pessoais sensíveis:** não coleta `player.Name`, `DisplayName`, chat, inventário, `TeleportData`, `LaunchData` ou coordenadas `Vector3`.
- **Envia o número da conta Roblox (`UserId`):** os eventos de jogador (`session_start`, `session_end`, `player_died`, `prompt_triggered` e `gamepass_prompt_finished`) mandam o `UserId` ao TallyBlox, no campo `roblox_user_id` e dentro do `session_id`. O `session_start` pode levar também o `UserId` de quem o jogador seguiu (`FollowUserId`) ou de quem o convidou (`ReferredByPlayerId`). O `server_heartbeat` não envia nenhum.
- **Orçamento rígido de rede:** a cada **45s** envia até 3 lotes de 100 eventos (fila limitada a 300; cheia, descarta primeiro interações; máx. 20 interações por jogador a cada 45s) para `https://tally.lgvssolutions.com/v1/ingest/batch`, com envio final no `BindToClose` (espera de cerca de 5s) e *circuit breaker* automático: pausa crescente após 3 falhas seguidas (2 a 15 min), respeito a `Retry-After` no HTTP 429, pausa de 30 min se a chave for recusada e descarte de lote inválido (HTTP 400/413).

## Eventos Coletados (Catálogo Fechado de 6 Eventos)

1. `server_heartbeat` — `#Players:GetPlayers()` e `is_closing`
2. `session_start` — `AccountAge`, `LocaleId`, país (`pcall`), `FollowUserId`, `GetJoinData()` (`pcall`)
3. `session_end` — duração da sessão e motivo (`player_removing` / `server_closing`)
4. `player_died` — `Humanoid.Died` (`seconds_since_join`, `death_index_in_session`)
5. `prompt_triggered` — `ProximityPromptService.PromptTriggered` (até 80 chars por campo)
6. `gamepass_prompt_finished` — `PromptGamePassPurchaseFinished` + `GetProductInfoAsync` em cache + deduplicação de cancelamentos repetidos

## Variáveis ao vivo (opcional, desligado por padrão)

Permite mudar valores do jogo pelo painel do TallyBlox sem derrubar servidores. Para ligar, troque no Script `local CONFIG_AO_VIVO = false` por `true`. O recurso também precisa estar publicado no painel e no servidor do TallyBlox; até lá, ligar não muda nada.

- **Sem requisição extra:** o envio de sempre informa a versão que o servidor do jogo já tem, e a resposta só traz valores quando há versão mais nova.
- **Onde ficam:** atributos de `ServerStorage.TallyBloxConfig`, visíveis só no servidor. Não crie um objeto com esse nome. `_version` é o último atributo gravado.
- **Só dados:** número, booleano ou texto (até 1000 bytes), no máximo 100. Nada é executado.
- **Prazo:** chega no próximo envio (a cada 45s). Depois de falhas, o Script faz pausas e pode levar 15 minutos ou mais (30 se a chave for recusada).
- **Sem resposta do TallyBlox:** fica o último valor recebido; um servidor novo usa o padrão do seu código.
- **Atenção:** quem controlar a sua conta do painel muda esses valores no jogo em execução. Nunca guarde senhas ou chaves em variáveis.

No código do seu jogo, leia na hora de usar, sempre com valor padrão:

```lua
local ServerStorage = game:GetService("ServerStorage")

local function lerConfig(nome, padrao)
	local pasta = ServerStorage:FindFirstChild("TallyBloxConfig")
	local valor = pasta and pasta:GetAttribute(nome)
	if type(valor) ~= type(padrao) then return padrao end
	return valor
end

local preco = lerConfig("PrecoEspada", 100)
```

Não use `valor or padrao`: quando o valor publicado é `false`, essa forma devolve o padrão.

Roteiro de teste: [`docs/teste-variaveis-ao-vivo.md`](docs/teste-variaveis-ao-vivo.md).

## Instalação (até 5 minutos)

1. Crie sua conta e cadastre seu jogo em [https://app-tallyblox.lgvssolutions.com](https://app-tallyblox.lgvssolutions.com).
2. Copie o script já preenchido com sua `API_KEY` e cole em `ServerScriptService` como um `Script`.
3. Em `Game Settings > Security`, habilite **Allow HTTP Requests**.
4. Teste no Studio (modo preview aceita `game.GameId == 0`) ou publique no Roblox.
