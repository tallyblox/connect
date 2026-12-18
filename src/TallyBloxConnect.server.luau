-- TallyBlox Connect (Lite v1.0.0) | https://github.com/tallyblox/connect
-- Somente leitura. Zero LocalScript, RemoteEvent, ProcessReceipt ou ofuscacao.
-- Cole este Script em ServerScriptService e substitua API_KEY pela chave do portal.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local LocalizationService = game:GetService("LocalizationService")

local API_KEY = "tb_live_COLE_SUA_CHAVE_AQUI"
local INGEST_URL = "https://tally.lgvssolutions.com/v1/ingest/batch"
local SDK_VERSION = "lite-1.0.0"
local BATCH_INTERVAL, MAX_BATCH, MAX_QUEUE, CANCEL_DEDUP_SEC = 45, 100, 300, 8

local queue, sessions, passCache, recentCancels = {}, {}, {}, {}
local consecutiveFails, pausedUntil, isSending, isClosing = 0, 0, false, false

local function enqueue(name, userId, sessionId, attrs)
	if API_KEY == "" or API_KEY:find("COLE_SUA_CHAVE") then return end
	if #queue >= MAX_QUEUE then table.remove(queue, 1) end
	table.insert(queue, {
		event_id = HttpService:GenerateGUID(false), event_name = name, occurred_at = os.time(),
		universe_id = game.GameId, place_id = game.PlaceId, job_id = game.JobId,
		sdk_version = SDK_VERSION, roblox_user_id = userId, session_id = sessionId, attributes = attrs,
	})
end

local function flush(closing)
	if isSending or #queue == 0 or (not closing and os.clock() < pausedUntil) then return end
	isSending = true
	local n = math.min(#queue, MAX_BATCH)
	local batch = {}
	for i = 1, n do batch[i] = queue[i] end
	local ok, res = pcall(function()
		return HttpService:RequestAsync({
			Url = INGEST_URL, Method = "POST",
			Headers = { ["Content-Type"] = "application/json", ["x-api-key"] = API_KEY },
			Body = HttpService:JSONEncode({ batch_id = HttpService:GenerateGUID(false), sent_at = os.time(), events = batch }),
		})
	end)
	if ok and res and res.Success then
		for _ = 1, n do table.remove(queue, 1) end
		consecutiveFails, pausedUntil = 0, 0
	else
		consecutiveFails += 1
		if consecutiveFails >= 3 then pausedUntil, consecutiveFails = os.clock() + 300, 0 end
	end
	isSending = false
end

local function onPlayerAdded(player)
	if sessions[player.UserId] then return end
	local now = os.time()
	local sid = string.format("s-%d-%d-%s", player.UserId, now, HttpService:GenerateGUID(false):sub(1, 8))
	sessions[player.UserId] = { id = sid, joinedAt = now, deaths = 0 }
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
	player.CharacterAdded:Connect(function(char)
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
	end)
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
	local act, obj, pname = (prompt.ActionText or ""):sub(1, 80), (prompt.ObjectText or ""):sub(1, 80), (prompt.Name or ""):sub(1, 80)
	if act == "" and obj == "" and pname == "" then return end
	enqueue("prompt_triggered", player.UserId, s.id, {
		action_text = act, object_text = obj, prompt_name = pname,
		seconds_since_join = math.max(0, os.time() - s.joinedAt),
	})
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
	local s = player and sessions[player.UserId]
	if not s then return end
	if not wasPurchased then
		local k = player.UserId .. ":" .. tostring(passId)
		if recentCancels[k] and os.clock() - recentCancels[k] < CANCEL_DEDUP_SEC then return end
		recentCancels[k] = os.clock()
	end
	local info = passCache[passId]
	if info == nil then
		local ok, res = pcall(MarketplaceService.GetProductInfo, MarketplaceService, passId, Enum.InfoType.GamePass)
		info = (ok and type(res) == "table") and { name = res.Name, price = res.PriceInRobux } or false
		passCache[passId] = info
	end
	enqueue("gamepass_prompt_finished", player.UserId, s.id, {
		game_pass_id = passId, was_purchased = wasPurchased,
		pass_name = info and info.name or nil, price_robux = info and info.price or nil,
		seconds_since_join = math.max(0, os.time() - s.joinedAt),
	})
end)

task.spawn(function()
	while not isClosing do
		enqueue("server_heartbeat", nil, nil, { player_count = #Players:GetPlayers(), is_closing = false })
		task.spawn(flush, false)
		task.wait(BATCH_INTERVAL)
	end
end)

game:BindToClose(function()
	isClosing = true
	for _, p in ipairs(Players:GetPlayers()) do endSession(p, "server_closing") end
	enqueue("server_heartbeat", nil, nil, { player_count = #Players:GetPlayers(), is_closing = true })
	local deadline = os.clock() + 2
	while #queue > 0 and os.clock() < deadline do
		flush(true)
		if #queue > 0 then task.wait(0.1) end
	end
end)
