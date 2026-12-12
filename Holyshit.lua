local ADDON_NAME = ...
local COOLDOWN = 60
local ATTACKED_MSG = "Help! I'm under attack!"
local MANA_MSG = "I'm out of Mojo!"

local HEAL_SPELL = "Heal"

local lastAttacked, lastMana = 0, 0
local outOfMana = false

local function InDungeon()
    local inInstance, instanceType = IsInInstance()
    return inInstance and instanceType == "party" and IsInGroup()
end

local function PowerCost(spellID)
    local getCost = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
    local costs = getCost and getCost(spellID)
    if costs then
        for _, c in ipairs(costs) do
            if c.type == 0 then return c.cost end
        end
    end
end

-- Mana cost of the highest known rank of Heal (nil if Heal is not known).
local function HealCost()
    local spellID
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(HEAL_SPELL)
        spellID = info and info.spellID
    elseif GetSpellInfo then
        spellID = select(7, GetSpellInfo(HEAL_SPELL))
    end
    return spellID and PowerCost(spellID)
end

local IsSecret

-- True when Heal can't be cast for lack of mana (nil if unknown). Uses the game's own
-- usability flag, since the mana numbers themselves can be secret values.
local function NotEnoughMana()
    if C_Spell and C_Spell.IsSpellUsable then
        local _, insufficient = C_Spell.IsSpellUsable(HEAL_SPELL)
        if not IsSecret(insufficient) then return insufficient and true or false end
    elseif IsUsableSpell then
        local _, insufficient = IsUsableSpell(HEAL_SPELL)
        if not IsSecret(insufficient) then return insufficient and true or false end
    end
    local cost, power = HealCost(), UnitPower("player", 0)
    if not cost or IsSecret(cost) or IsSecret(power) then return nil end
    return power < cost
end

local function CheckMana()
    if not InDungeon() or UnitPowerType("player") ~= 0 then return end
    if not UnitAffectingCombat("player") then
        outOfMana = false
        return
    end
    local low = NotEnoughMana()
    if low == nil then return end
    if low then
        if not outOfMana and GetTime() - lastMana >= COOLDOWN then
            outOfMana = true
            lastMana = GetTime()
            SendChatMessage(MANA_MSG, "PARTY")
            DoEmote("OOM")
        end
    else
        outOfMana = false
    end
end

local lastFalling = 0
local FALL_GRACE = 1

-- EXPERIMENT: yell only on the Nth hit within HIT_WINDOW seconds, to cut noise when Fade solves it.
-- To roll back to yelling on the first hit, set YELL_ON_HIT = 1.
local YELL_ON_HIT = 2
local HIT_WINDOW = 5
local hits, lastHit = 0, 0

local function OnDamageTaken()
    if not InDungeon() then return end
    local now = GetTime()
    if now - lastFalling < FALL_GRACE then return end -- fall damage doesn't count
    -- UNIT_COMBAT and the UNIT_HEALTH fallback can report the same hit; count it once.
    if now - lastHit < 0.15 then return end
    if now - lastHit > HIT_WINDOW then hits = 0 end
    lastHit = now
    hits = hits + 1
    if hits >= YELL_ON_HIT and now - lastAttacked >= COOLDOWN then
        lastAttacked = now
        hits = 0
        SendChatMessage(ATTACKED_MSG, "YELL")
        DoEmote("HELPME")
    end
end

function IsSecret(v)
    return issecretvalue and issecretvalue(v)
end

-- Aggro alert: red screen glow and big blinking text while a mob is attacking you.
-- Casting Fade calms it for FADE_CALM_SECONDS; losing aggro removes it.
local FADE_NAME = "Fade"
local FADE_CALM_SECONDS = 10
local calmUntil = 0

-- Own frames parented to UIParent so Blizzard's frames are never modified (avoids taint).
local alert = CreateFrame("Frame", nil, UIParent)
alert:SetAllPoints(UIParent)
alert:SetFrameStrata("FULLSCREEN_DIALOG")
alert:Hide()

local glow = alert:CreateTexture(nil, "BACKGROUND")
glow:SetAllPoints(alert)
glow:SetTexture("Interface\\FullScreenTextures\\LowHealth")
glow:SetBlendMode("ADD")

local alertText = alert:CreateFontString(nil, "OVERLAY")
alertText:SetFont(STANDARD_TEXT_FONT, 64, "THICKOUTLINE")
alertText:SetPoint("TOP", UIParent, "TOP", 0, -180)

local function HasAggro()
    if not InDungeon() then return false end
    local status = UnitThreatSituation("player")
    if status == nil or IsSecret(status) then return false end
    return status >= 2
end

local function UpdateAlert()
    if not HasAggro() then
        alert:Hide()
        return
    end
    alert:Show()
    local now = GetTime()
    if now < calmUntil then
        glow:SetAlpha(0.25)
        alertText:SetFont(STANDARD_TEXT_FONT, 28, "OUTLINE")
        alertText:SetText("Faded - still on you")
        alertText:SetTextColor(1, 0.6, 0.2)
        alertText:SetAlpha(0.8)
    else
        local pulse = 0.5 + 0.5 * math.abs(math.sin(now * 4))
        glow:SetAlpha(0.4 + 0.6 * pulse)
        alertText:SetFont(STANDARD_TEXT_FONT, 64, "THICKOUTLINE")
        alertText:SetText("UNDER ATTACK!")
        alertText:SetTextColor(1, 0, 0)
        alertText:SetAlpha(0.4 + 0.6 * pulse)
    end
end

local function SpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
    return GetSpellInfo(spellID)
end

local lastHealth
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("UNIT_COMBAT")
frame:RegisterUnitEvent("UNIT_HEALTH", "player")
frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
frame:RegisterEvent("UNIT_POWER_UPDATE")

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON_NAME then
            HolyshitDB = HolyshitDB or {}
            local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
            local version = getMeta and getMeta(ADDON_NAME, "Version") or "?"
            print("|cff00ff00Holyshit|r " .. version .. " loaded. Type /holyshit.")
        end
    elseif event == "UNIT_COMBAT" then
        local unit, action = ...
        if unit == "player" and not IsSecret(action) and action == "WOUND" then OnDamageTaken() end
    elseif event == "UNIT_HEALTH" then
        -- Fallback when combat details are hidden: a health drop means damage taken.
        local hp = UnitHealth("player")
        if not IsSecret(hp) then
            if lastHealth and hp < lastHealth then OnDamageTaken() end
            lastHealth = hp
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        if spellID and not IsSecret(spellID) and SpellName(spellID) == FADE_NAME then
            calmUntil = GetTime() + FADE_CALM_SECONDS
        end
    elseif event == "UNIT_POWER_UPDATE" then
        if ... == "player" then CheckMana() end
    end
end)

local elapsedSum = 0
frame:SetScript("OnUpdate", function(_, elapsed)
    if IsFalling() then lastFalling = GetTime() end
    elapsedSum = elapsedSum + elapsed
    if elapsedSum >= 0.05 then
        elapsedSum = 0
        UpdateAlert()
    end
end)

-- Shadow Word: Death safety marker: the caster takes damage equal to what it deals, so it is
-- only safe when it kills the current target. Unsafe shows a big red X on the spell's button.
local SWD_NAME = "Shadow Word: Death"
local SWD_BUTTONS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
    "MultiBarRightButton", "MultiBarLeftButton" }
local swdMarks = {}

local function SpellIDByName(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(name)
        return info and info.spellID
    end
    return GetSpellInfo and select(7, GetSpellInfo(name))
end

local function SwdMinDamage()
    local id = SpellIDByName(SWD_NAME)
    if not id then return nil, false end
    local getDesc = (C_Spell and C_Spell.GetSpellDescription) or GetSpellDescription
    local desc = getDesc and getDesc(id)
    if not desc or IsSecret(desc) then return nil, true end
    local low = desc:match("(%d+) to %d+") or desc:match("%d+")
    return tonumber(low), true
end

-- Returns true (safe: guaranteed kill), false (unsafe) or nil (unknown / spell not known).
local function SwdSafe()
    local minDamage, known = SwdMinDamage()
    if not known then return nil end
    if not minDamage then return nil end
    if not UnitExists("target") or not UnitCanAttack("player", "target") then return false end
    local hp = UnitHealth("target")
    if IsSecret(hp) then return nil end
    return minDamage >= hp
end

local function SwdMark(button)
    local mark = swdMarks[button]
    if not mark then
        mark = CreateFrame("Frame", nil, UIParent)
        mark:SetFrameStrata("FULLSCREEN")
        mark:SetAllPoints(button)
        mark.text = mark:CreateFontString(nil, "OVERLAY")
        mark.text:SetFont(STANDARD_TEXT_FONT, 40, "THICKOUTLINE")
        mark.text:SetPoint("CENTER")
        mark.text:SetText("X")
        mark.text:SetTextColor(1, 0, 0)
        swdMarks[button] = mark
    end
    return mark
end

local function UpdateSwdMarks()
    local safe = SwdSafe()
    for _, prefix in ipairs(SWD_BUTTONS) do
        for i = 1, 12 do
            local button = _G[prefix .. i]
            if button then
                local show = false
                if safe == false and button:IsVisible() and button.action and HasAction(button.action) then
                    local kind, id = GetActionInfo(button.action)
                    show = kind == "spell" and id and not IsSecret(id) and SpellName(id) == SWD_NAME
                end
                if show then
                    local mark = SwdMark(button)
                    mark:SetAllPoints(button)
                    mark:Show()
                elseif swdMarks[button] then
                    swdMarks[button]:Hide()
                end
            end
        end
    end
end

local swdElapsed = 0
frame:HookScript("OnUpdate", function(_, elapsed)
    swdElapsed = swdElapsed + elapsed
    if swdElapsed >= 0.2 then
        swdElapsed = 0
        UpdateSwdMarks()
    end
end)

SLASH_HOLYSHIT1 = "/holyshit"
SlashCmdList["HOLYSHIT"] = function()
    local cost = HealCost()
    print("|cff00ff00Holyshit|r: attacked/mana messages repeat at most every " .. COOLDOWN .. "s. Heal cost: " .. (cost or "unknown"))
end

-- Manual triggers, ignoring the cooldowns.
SLASH_HOLYSHITFLEE1 = "/flee"
SlashCmdList["HOLYSHITFLEE"] = function()
    SendChatMessage(ATTACKED_MSG, "YELL")
    DoEmote("HELPME")
end

SLASH_HOLYSHITOOM1 = "/oom"
SlashCmdList["HOLYSHITOOM"] = function()
    SendChatMessage(MANA_MSG, IsInGroup() and "PARTY" or "SAY")
    DoEmote("OOM")
end
