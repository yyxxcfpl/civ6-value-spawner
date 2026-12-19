--[[ =========================================================================
	数值生成器 (Value Spawner) —— UI 面板

	界面脚本是只读沙箱（ChangeGoldBalance 在 UI 里是 nil），所以这里只：
	 1. 显示数值、收输入
	 2. 通过引擎中介操作把请求送到内核：
	    UI.RequestPlayerOperation(pid, PlayerOperations.EXECUTE_SCRIPT, {
	        OnStart = "VS_Execute", playerID = pid, kind = ..., amount = ...
	    })
	 3. 监听内核回传 LuaEvents.VS_Sync 刷新显示
========================================================================= ]]

print("[ValueSpawner/UI] 界面脚本已加载");

local MAX_INPUT_AMOUNT = 1000000000;
local EVENT_NAME       = "VS_Execute";

local m_panelOpen   = true;
local m_goldPerTurn = 0;
local m_pendingKind = nil;
local m_nonce       = 0;

local function Log(msg)
	print("[ValueSpawner/UI] " .. tostring(msg));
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

local function SetStatus(text)
	Try(function() Controls.VS_Status:SetText(text or ""); end);
end

local function FormatNumber(value)
	if type(value) ~= "number" then
		return "—";
	end
	return string.format("%d", math.floor(value + 0.5));
end

local function GetLocalPlayerID()
	local playerID = Try(function() return Game.GetLocalPlayer(); end);
	if type(playerID) ~= "number" or playerID < 0 then
		return nil;
	end
	return playerID;
end

local function RefreshDisplay()
	local playerID = GetLocalPlayerID();
	if playerID == nil then
		return;
	end

	local pPlayer = Players[playerID];
	if pPlayer == nil then
		return;
	end

	local gold  = Try(function() return pPlayer:GetTreasury():GetGoldBalance(); end);
	local faith = Try(function() return pPlayer:GetReligion():GetFaithBalance(); end);
	local favor = Try(function() return pPlayer:GetFavor(); end);
	if type(favor) ~= "number" then
		favor = Try(function() return pPlayer:GetDiplomacy():GetFavor(); end);
	end

	Try(function()
		Controls.VS_Balances:SetText(L("LOC_VS_BALANCE_LINE",
			FormatNumber(gold), FormatNumber(m_goldPerTurn),
			FormatNumber(faith), FormatNumber(favor)));
	end);
end

-- 内核回传
local function OnSync(payload)
	if type(payload) ~= "table" then
		return;
	end
	if type(payload.goldPerTurn) == "number" then
		m_goldPerTurn = math.floor(payload.goldPerTurn);
	end
	if type(payload.msg) == "string" and payload.msg ~= "" then
		SetStatus(payload.msg);
	elseif m_pendingKind ~= nil and payload.gold ~= nil then
		SetStatus("");
	end
	m_pendingKind = nil;

	Try(function()
		Controls.VS_Balances:SetText(L("LOC_VS_BALANCE_LINE",
			FormatNumber(payload.gold), FormatNumber(m_goldPerTurn),
			FormatNumber(payload.faith), FormatNumber(payload.favor)));
	end);
end

local function ReadAmount()
	local rawText = "";
	Try(function() rawText = Controls.VS_Amount:GetText() or ""; end);
	rawText = string.gsub(rawText, "%s", "");

	local amount = tonumber(rawText);
	if amount == nil then
		SetStatus(L("LOC_VS_ERR_NOT_NUMBER"));
		return nil;
	end
	amount = math.floor(amount);
	if math.abs(amount) > MAX_INPUT_AMOUNT then
		SetStatus(L("LOC_VS_ERR_TOO_BIG"));
		return nil;
	end
	return amount;
end

-- 通过引擎中介操作把请求送到内核
-- 同时发两份：自定义事件名 + 引擎已知的 EventPopupChoice，nonce 相同以便内核去重
local function SendToCore(kind, amount)
	local playerID = GetLocalPlayerID();
	if playerID == nil then
		SetStatus(L("LOC_VS_ERR_NO_GAME"));
		return false;
	end

	m_nonce = m_nonce + 1;

	local function Send(eventName)
		local params = {
			OnStart = eventName,
			playerID = playerID,
			kind = kind,
			amount = amount,
			nonce = m_nonce,
		};
		local bOk = Try(function()
			UI.RequestPlayerOperation(playerID, PlayerOperations.EXECUTE_SCRIPT, params);
			return true;
		end);
		return bOk == true;
	end

	local b1 = Send(EVENT_NAME);
	local b2 = Send("EventPopupChoice");

	Log(string.format("EXECUTE_SCRIPT kind=%s amount=%s nonce=%s 结果=%s/%s",
		tostring(kind), tostring(amount), tostring(m_nonce), tostring(b1), tostring(b2)));
	return b1 or b2;
end

local function DoGenerate(kind)
	local amount = ReadAmount();
	if amount == nil then
		return;
	end

	if kind ~= "GOLD_PER_TURN" and amount == 0 then
		SetStatus(L("LOC_VS_ERR_ZERO"));
		return;
	end
	if kind == "GOLD_PER_TURN" then
		if amount < 0 then
			SetStatus(L("LOC_VS_ERR_PER_TURN_NEGATIVE"));
			return;
		end
		m_goldPerTurn = amount;
	end

	m_pendingKind = kind;
	SetStatus(L("LOC_VS_SENT"));

	if not SendToCore(kind, amount) then
		SetStatus(L("LOC_VS_ERR_NO_CHANNEL"));
	end
end

local function ClearPerTurn()
	m_goldPerTurn = 0;
	m_pendingKind = "GOLD_PER_TURN";
	SetStatus(L("LOC_VS_SENT"));
	if not SendToCore("GOLD_PER_TURN", 0) then
		SetStatus(L("LOC_VS_ERR_NO_CHANNEL"));
	end
end

local function SetPanelOpen(bOpen)
	m_panelOpen = bOpen and true or false;
	Try(function() Controls.VS_Panel:SetHide(not m_panelOpen); end);
	Try(function()
		Controls.VS_ToggleButton:SetText(m_panelOpen and L("LOC_VS_HIDE_BUTTON") or L("LOC_VS_OPEN_BUTTON"));
	end);
	if m_panelOpen then
		RefreshDisplay();
	end
end

local function Hook(control, callback)
	Try(function() control:RegisterCallback(Mouse.eLClick, callback); end);
	Try(function() control:RegisterCallback(Mouse.eMouseEnter, function() UI.PlaySound("Main_Menu_Mouse_Over"); end); end);
end

local function Initialize()
	Try(function() Controls.VS_Panel:SetHide(not m_panelOpen); end);
	Try(function() Controls.VS_ToggleButton:SetText(L("LOC_VS_HIDE_BUTTON")); end);
	Try(function()
		if (Controls.VS_Amount:GetText() or "") == "" then
			Controls.VS_Amount:SetText("100");
		end
	end);

	Hook(Controls.VS_ToggleButton,      function() SetPanelOpen(not m_panelOpen); end);
	Hook(Controls.VS_GoldButton,        function() DoGenerate("GOLD"); end);
	Hook(Controls.VS_GoldPerTurnButton, function() DoGenerate("GOLD_PER_TURN"); end);
	Hook(Controls.VS_FaithButton,       function() DoGenerate("FAITH"); end);
	Hook(Controls.VS_FavorButton,       function() DoGenerate("FAVOR"); end);
	Hook(Controls.VS_ClearButton,       ClearPerTurn);
	Hook(Controls.VS_CloseButton,       function() SetPanelOpen(false); end);

	Try(function() ContextPtr:SetHide(false); return true; end);
	Try(function() LuaEvents.VS_Sync.Add(OnSync); return true; end);
	Try(function()
		Events.LocalPlayerTurnEnd.Add(function() RefreshDisplay(); end);
	end);

	RefreshDisplay();
	Log("UI ready");
end

Initialize();
