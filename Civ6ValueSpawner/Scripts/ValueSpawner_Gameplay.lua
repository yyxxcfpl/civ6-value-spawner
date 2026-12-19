--[[ =========================================================================
	数值生成器 (Value Spawner) —— 内核脚本

	Civ6 里界面脚本不能直接改金币/信仰/外交点数，UI -> 内核 也没有通用事件通道。
	唯一正规的做法是走引擎中介的操作：
	    UI:      UI.RequestPlayerOperation(pid, PlayerOperations.EXECUTE_SCRIPT, params)
	    params.OnStart = "VS_Execute"   -- 让引擎在内核里触发这个 GameEvent
	    内核:    GameEvents.VS_Execute.Add(handler) -> 真正改数值
	（BlackDeath 剧本就是把界面选择这样送到内核的。）

	本脚本负责：
	 1. 处理 GOLD / FAITH / FAVOR / GOLD_PER_TURN 四种请求
	 2. 回合金存进玩家属性，每回合开始结算
	 3. 结果通过 LuaEvents.VS_Sync 回传给界面刷新
========================================================================= ]]

print("[ValueSpawner] 内核脚本已加载");

local MAX_ABS_AMOUNT     = 1000000000;
local PROP_GOLD_PER_TURN = "VS_GoldPerTurn";
local EVENT_NAME         = "VS_Execute";
-- 备用事件名：引擎已知的、带参数表的 GameEvent（UI 侧会同一请求发两份，nonce 去重）
local FALLBACK_EVENT     = "EventPopupChoice";

local m_seenNonce        = nil;

local function Log(msg)
	print("[ValueSpawner] " .. tostring(msg));
end

local function Try(fn)
	local bOk, value = pcall(fn);
	if bOk then
		return value;
	end
	return nil;
end

local function L(key, ...)
	local bOk, text = pcall(Locale.Lookup, key, ...);
	if bOk and type(text) == "string" then
		return text;
	end
	return key;
end

-- =========================================================================
-- 读写状态
-- =========================================================================
local function GetGold(pPlayer)
	return Try(function() return pPlayer:GetTreasury():GetGoldBalance(); end);
end

local function GetFaith(pPlayer)
	return Try(function() return pPlayer:GetReligion():GetFaithBalance(); end);
end

local function GetFavor(pPlayer)
	local v = Try(function() return pPlayer:GetFavor(); end);
	if type(v) == "number" then
		return v;
	end
	v = Try(function() return pPlayer:GetDiplomacy():GetFavor(); end);
	if type(v) == "number" then
		return v;
	end
	return nil;
end

local function ChangeGold(pPlayer, delta)
	return Try(function() pPlayer:GetTreasury():ChangeGoldBalance(delta); return true; end) == true;
end

local function ChangeFaith(pPlayer, delta)
	return Try(function() pPlayer:GetReligion():ChangeFaithBalance(delta); return true; end) == true;
end

local function ChangeFavor(pPlayer, delta)
	if Try(function() pPlayer:GetDiplomacy():ChangeFavor(delta); return true; end) == true then
		return true;
	end
	if Try(function() pPlayer:ChangeFavor(delta); return true; end) == true then
		return true;
	end
	return false;
end

local function GetGoldPerTurn(pPlayer)
	local v = Try(function() return pPlayer:GetProperty(PROP_GOLD_PER_TURN); end);
	if type(v) ~= "number" then
		return 0;
	end
	return math.floor(v);
end

local function SetGoldPerTurn(pPlayer, value)
	Try(function() pPlayer:SetProperty(PROP_GOLD_PER_TURN, value); return true; end);
end

-- =========================================================================
-- 回传界面
-- =========================================================================
local function BuildPayload(pPlayer, msg)
	local payload = { msg = msg or "" };
	if pPlayer ~= nil then
		payload.gold = GetGold(pPlayer);
		payload.faith = GetFaith(pPlayer);
		payload.favor = GetFavor(pPlayer);
		payload.goldPerTurn = GetGoldPerTurn(pPlayer);
	end
	return payload;
end

local function SyncToUI(pPlayer, msg)
	local payload = BuildPayload(pPlayer, msg);
	local bOk = Try(function() LuaEvents.VS_Sync(payload); return true; end);
	if bOk ~= true then
		Try(function() LuaEvents.VS_Sync.Call(payload); return true; end);
	end
end

-- =========================================================================
-- 处理请求（由引擎通过 GameEvents 触发）
-- =========================================================================
local function HandleRequest(a, b)
	-- 兼容 (playerID, params) 和 (params) 两种签名
	local playerID, params;
	if type(a) == "table" then
		params = a;
		playerID = params.playerID;
	else
		playerID = a;
		params = b;
	end

	if type(params) ~= "table" then
		Log("收到事件但参数不是 table: a=" .. tostring(a) .. " b=" .. tostring(b));
		return;
	end

	-- 同一请求可能经两条事件通道各到一次，按 nonce 去重
	local nonce = params.nonce;
	if nonce ~= nil then
		if m_seenNonce == nonce then
			Log("重复投递，忽略 nonce=" .. tostring(nonce));
			return;
		end
		m_seenNonce = nonce;
	end

	if type(playerID) ~= "number" or playerID < 0 then
		playerID = Game.GetLocalPlayer();
	end

	local pPlayer = Players[playerID];
	if pPlayer == nil then
		Log("找不到玩家 " .. tostring(playerID));
		return;
	end

	local kind = params.kind;
	local amount = math.floor(tonumber(params.amount) or 0);

	Log(string.format("收到请求 kind=%s amount=%s", tostring(kind), tostring(amount)));

	if kind == "QUERY" then
		SyncToUI(pPlayer, "");
		return;
	end

	if math.abs(amount) > MAX_ABS_AMOUNT then
		SyncToUI(pPlayer, L("LOC_VS_ERR_TOO_BIG"));
		return;
	end

	if kind == "GOLD_PER_TURN" then
		if amount < 0 then
			SyncToUI(pPlayer, L("LOC_VS_ERR_PER_TURN_NEGATIVE"));
			return;
		end
		SetGoldPerTurn(pPlayer, amount);
		if amount > 0 then
			SyncToUI(pPlayer, L("LOC_VS_DONE_PER_TURN", tostring(amount)));
		else
			SyncToUI(pPlayer, L("LOC_VS_PER_TURN_CLEARED"));
		end
		return;
	end

	if amount == 0 then
		SyncToUI(pPlayer, L("LOC_VS_ERR_ZERO"));
		return;
	end

	local resourceName = "";
	local bChanged = false;

	if kind == "GOLD" then
		resourceName = L("LOC_VS_GOLD");
		bChanged = ChangeGold(pPlayer, amount);
	elseif kind == "FAITH" then
		resourceName = L("LOC_VS_FAITH");
		bChanged = ChangeFaith(pPlayer, amount);
	elseif kind == "FAVOR" then
		resourceName = L("LOC_VS_FAVOR");
		bChanged = ChangeFavor(pPlayer, amount);
	else
		return;
	end

	if not bChanged then
		SyncToUI(pPlayer, L("LOC_VS_ERR_WRITE", tostring(kind)));
		return;
	end

	if amount > 0 then
		SyncToUI(pPlayer, L("LOC_VS_DONE_PLUS", tostring(amount), resourceName));
	else
		SyncToUI(pPlayer, L("LOC_VS_DONE_MINUS", tostring(-amount), resourceName));
	end
end

-- =========================================================================
-- 每回合开始结算回合金
-- =========================================================================
local function OnPlayerTurnStarted(playerID)
	if playerID ~= Game.GetLocalPlayer() then
		return;
	end
	local pPlayer = Players[playerID];
	if pPlayer == nil then
		return;
	end
	local perTurn = GetGoldPerTurn(pPlayer);
	if perTurn <= 0 then
		return;
	end
	if ChangeGold(pPlayer, perTurn) then
		Log("回合金结算 +" .. tostring(perTurn));
		SyncToUI(pPlayer, "");
	end
end

-- =========================================================================
-- 注册
-- =========================================================================
if GameEvents ~= nil then
	local function Register(name, handler)
		local bOk = Try(function() GameEvents[name].Add(handler); return true; end);
		Log("GameEvents." .. name .. " 注册=" .. tostring(bOk == true));
		return bOk == true;
	end

	Register(EVENT_NAME, HandleRequest);
	Register(FALLBACK_EVENT, HandleRequest);
	Try(function() GameEvents.PlayerTurnStarted.Add(OnPlayerTurnStarted); return true; end);
	Log("PlayerTurnStarted 注册完成");
end

print("[ValueSpawner] 监听注册完成");
