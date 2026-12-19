-- TallyBlox Connect (Lite v1.0.0) | https://github.com/tallyblox/connect
-- Somente leitura (exceto com CONFIG_AO_VIVO). Zero LocalScript, RemoteEvent, ProcessReceipt ou ofuscacao.
-- Cole este Script em ServerScriptService e substitua API_KEY pela chave do portal.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local LocalizationService = game:GetService("LocalizationService")
local ServerStorage = game:GetService("ServerStorage")

local API_KEY = "tb_live_COLE_SUA_CHAVE_AQUI"
local INGEST_URL = "https://tally.lgvssolutions.com/v1/ingest/batch"
local SDK_VERSION = "lite-1.0.0"
local BATCH_INTERVAL, MAX_BATCH, MAX_QUEUE, CANCEL_DEDUP_SEC = 45, 100, 300, 8

local queue, sessions, passCache = {}, {}, {}
local consecutiveFails, pausedUntil, inFlight, isClosing = 0, 0, 0, false

-- Fila cheia: descarta primeiro interacoes (prompts), depois o evento mais antigo.
local function makeRoom(incoming)
	for i, e in ipairs(queue) do
		if e.event_name == "prompt_triggered" then table.remove(queue, i) return true end
	end
	if incoming == "prompt_triggered" then return false end
	table.remove(queue, 1)
	return true
end

local function cut(s)
	s = (s or ""):sub(1, 80)
	while not utf8.len(s) do s = s:sub(1, -2) end
	return s
end

local function enqueue(name, userId, sessionId, attrs)
	if API_KEY == "" or API_KEY:find("COLE_SUA_CHAVE") then return end
	if #queue >= MAX_QUEUE and not makeRoom(name) then return end
	table.insert(queue, {
		event_id = HttpService:GenerateGUID(false), event_name = name, occurred_at = os.time(),
		universe_id = game.GameId, place_id = game.PlaceId, job_id = game.JobId,
		sdk_version = SDK_VERSION, roblox_user_id = userId, session_id = sessionId, attributes = attrs,
	})
end

-- Variaveis ao vivo, DESLIGADO por padrao. Ligado, grava os valores do painel como atributos
-- de ServerStorage.TallyBloxConfig. So dados (numero, booleano, texto): nada e executado.
local CONFIG_AO_VIVO = false
local configVersion, configFolder = 0, nil

local function applyConfig(body) -- chamar com pcall: resposta malformada gera erro antes de gravar
	local config = HttpService:JSONDecode(body).config
	if not config or config.version <= configVersion then return end
	local values, count = {}, 0
	for name, value in pairs(config.values) do
		local kind = type(value)
		if count < 100 and #name <= 50 and name:match("^%a[%w_]*$") and not name:match("^RBX")
			and (kind == "number" or kind == "boolean" or (kind == "string" and #value <= 1000)) then
			values[name], count = value, count + 1
		end
	end
	local folder = configFolder or Instance.new("Configuration")
	for name in pairs(folder:GetAttributes()) do
		if name ~= "_version" and values[name] == nil then folder:SetAttribute(name, nil) end
	end
	for name, value in pairs(values) do folder:SetAttribute(name, value) end
	folder:SetAttribute("_version", config.version) -- por ultimo: avisa que tudo ja foi aplicado
	if not configFolder then folder.Name, folder.Parent = "TallyBloxConfig", ServerStorage end
	configFolder, configVersion = folder, config.version
end

local function flush(closing)
	if #queue == 0 or (not closing and (inFlight > 0 or os.clock() < pausedUntil)) then return end
	inFlight += 1
	local batch = {}
	for i = 1, math.min(#queue, MAX_BATCH) do batch[i] = table.remove(queue, 1) end
	local ok, res = pcall(function()
		return HttpService:RequestAsync({
			Url = INGEST_URL, Method = "POST",
			Headers = { ["Content-Type"] = "application/json", ["x-api-key"] = API_KEY },
			Body = HttpService:JSONEncode({ batch_id = HttpService:GenerateGUID(false), sent_at = os.time(), events = batch,
				config_version = CONFIG_AO_VIVO and configVersion or nil }),
		})
	end)
	inFlight -= 1
	local code = ok and res.StatusCode or 0
	if ok and res.Success then
		consecutiveFails, pausedUntil = 0, 0
		if CONFIG_AO_VIVO and not closing and not pcall(applyConfig, res.Body) then warn("[TallyBlox] configuracao ignorada") end
		return true
	end
	if code == 400 or code == 413 then warn("[TallyBlox] lote descartado, HTTP " .. code) return end
	for i = #batch, 1, -1 do table.insert(queue, 1, batch[i]) end
	while #queue > MAX_QUEUE do makeRoom() end
	consecutiveFails += 1
	if code == 401 or code == 403 then
		pausedUntil = os.clock() + 1800
		warn("[TallyBlox] chave recusada, HTTP " .. code)
	elseif code == 429 then
		local headers = res.Headers or {}
		local wait = tonumber(headers["retry-after"] or headers["Retry-After"]) or 60 * 2 ^ (consecutiveFails - 1)
		pausedUntil = os.clock() + math.clamp(wait, 1, 900) + math.random(0, 15)
	elseif consecutiveFails >= 3 then
		pausedUntil = os.clock() + math.min(120 * 2 ^ (consecutiveFails - 3), 900) + math.random(0, 30)
	end
end

local function onPlayerAdded(player)
	if sessions[player.UserId] then return end
	local now = os.time()
	local sid = string.format("s-%d-%d-%s", player.UserId, now, HttpService:GenerateGUID(false):sub(1, 8))
	sessions[player.UserId] = { id = sid, joinedAt = now, deaths = 0, cancels = {}, prompts = 0, window = 0 }
	local function onCharacter(char)
		local cur = sessions[player.UserId]
		if not cur or cur.char == char then return end
		cur.char = char
		local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 10)
		if not hum then return end
		hum.Died:Connect(function()
			local st = sessions[player.UserId]
			if not st then return end
			st.deaths += 1
			enqueue("player_died", player.UserId, st.id, {
				seconds_since_join = math.max(0, os.time() - st.joinedAt), death_index_in_session = st.deaths,
			})
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then task.spawn(onCharacter, player.Character) end
	local okCountry, country = pcall(LocalizationService.GetCountryRegionForPlayerAsync, LocalizationService, player)
	local okJoin, join = pcall(player.GetJoinData, player)
	join = (okJoin and type(join) == "table") and join or {}
	local joinSource = type(join.GameJoinContext) == "table" and join.GameJoinContext.JoinSource or nil
	enqueue("session_start", player.UserId, sid, {
		account_age_days = player.AccountAge, locale_id = player.LocaleId,
		country_code = okCountry and country or nil,
		follow_user_id = player.FollowUserId ~= 0 and player.FollowUserId or nil,
		source_game_id = join.SourceGameId, source_place_id = join.SourcePlaceId,
		referred_by_player_id = join.ReferredByPlayerId,
		join_source = joinSource ~= nil and tostring(joinSource) or nil,
	})
end

local function endSession(player, reason)
	local s = sessions[player.UserId]
	if not s then return end
	sessions[player.UserId] = nil
	enqueue("session_end", player.UserId, s.id, {
		duration_seconds = math.max(0, os.time() - s.joinedAt), close_reason = reason,
	})
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in ipairs(Players:GetPlayers()) do task.spawn(onPlayerAdded, p) end
Players.PlayerRemoving:Connect(function(player) endSession(player, "player_removing") end)

ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
	local s = player and sessions[player.UserId]
	if not s then return end
	local act, obj, pname = cut(prompt.ActionText), cut(prompt.ObjectText), cut(prompt.Name)
	if act == "" and obj == "" and pname == "" then return end
	if os.clock() - s.window >= BATCH_INTERVAL then s.window, s.prompts = os.clock(), 0 end
	s.prompts += 1
	if s.prompts > 20 then return end
	enqueue("prompt_triggered", player.UserId, s.id, {
		action_text = act, object_text = obj, prompt_name = pname,
		seconds_since_join = math.max(0, os.time() - s.joinedAt),
	})
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
	local s = player and sessions[player.UserId]
	if not s then return end
	if not wasPurchased then
		local k, recentCancels = passId, s.cancels
		if recentCancels[k] and os.clock() - recentCancels[k] < CANCEL_DEDUP_SEC then return end
		recentCancels[k] = os.clock()
	end
	local info = passCache[passId]
	local attrs = {
		game_pass_id = passId, was_purchased = wasPurchased,
		pass_name = info and info.name, price_robux = info and info.price,
		seconds_since_join = math.max(0, os.time() - s.joinedAt),
	}
	enqueue("gamepass_prompt_finished", player.UserId, s.id, attrs)
	if info then return end
	local ok, res = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, passId, Enum.InfoType.GamePass)
	if not ok or type(res) ~= "table" then return end
	passCache[passId] = { name = res.Name, price = res.PriceInRobux }
	attrs.pass_name, attrs.price_robux = res.Name, res.PriceInRobux
end)

task.spawn(function()
	while not isClosing do
		enqueue("server_heartbeat", nil, nil, { player_count = #Players:GetPlayers(), is_closing = false })
		task.spawn(function()
			for _ = 1, 3 do
				if not flush(false) or #queue < MAX_BATCH then break end
			end
		end)
		task.wait(BATCH_INTERVAL)
	end
end)

game:BindToClose(function()
	isClosing = true
	for _, p in ipairs(Players:GetPlayers()) do endSession(p, "server_closing") end
	enqueue("server_heartbeat", nil, nil, { player_count = #Players:GetPlayers(), is_closing = true })
	local deadline, pause = os.clock() + 5, 0.25
	while (#queue > 0 or inFlight > 0) and os.clock() < deadline do
		if #queue > 0 then task.spawn(flush, true) end
		task.wait(pause)
		pause = math.min(pause * 2, 2)
	end
end)
