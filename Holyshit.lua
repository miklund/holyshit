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

local function OnDamageTaken()
    if not InDungeon() then return end
    if GetTime() - lastFalling < FALL_GRACE then return end -- fall damage doesn't count
    if GetTime() - lastAttacked >= COOLDOWN then
        lastAttacked = GetTime()
        SendChatMessage(ATTACKED_MSG, "YELL")
        DoEmote("HELPME")
    end
end

function IsSecret(v)
    return issecretvalue and issecretvalue(v)
end

-- Mob count: how many hostile mobs (with a visible nameplate) are targeting each group member.
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local badges = {} -- frame -> { icon, text }
local counts = {} -- unit token -> number of mobs

-- Own frame parented to UIParent so Blizzard's secure frames are never modified (avoids taint).
local overlay = CreateFrame("Frame", nil, UIParent)
overlay:SetAllPoints(UIParent)
overlay:SetFrameStrata("HIGH")

local function GetBadge(frame)
    local b = badges[frame]
    if not b then
        local icon = overlay:CreateTexture(nil, "OVERLAY", nil, 1)
        icon:SetSize(16, 16)
        icon:SetTexture(SKULL)
        local text = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        text:SetPoint("CENTER", icon, "CENTER", 0, 0)
        b = { icon = icon, text = text }
        badges[frame] = b
    end
    return b
end

-- Absolute positioning; the badge is never anchored to Blizzard's protected frames.
local function PlaceBadge(b, frame)
    local right, top = frame:GetRight(), frame:GetTop()
    if not right then return false end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", (right - 2) * ratio, (top - 2) * ratio)
    return true
end

local function ShowBadge(frame, unit)
    local b = GetBadge(frame)
    local n = unit and counts[unit] or 0
    if n > 0 and frame:IsVisible() and PlaceBadge(b, frame) then
        b.icon:Show()
        b.text:SetText(n)
        b.text:Show()
    else
        b.icon:Hide()
        b.text:Hide()
    end
end

local function GroupUnits()
    local units = { "player" }
    local prefix, n = "party", GetNumSubgroupMembers()
    if IsInRaid() then prefix, n = "raid", GetNumGroupMembers() end
    for i = 1, n do units[#units + 1] = prefix .. i end
    return units
end

local stats = { plates = 0, secret = 0, counted = 0 }

-- Returns the group unit this nameplate's mob is targeting, nil if none, or false if unreadable (secret).
local function TargetedUnit(np, units)
    local canAttack, dead = UnitCanAttack("player", np), UnitIsDead(np)
    if IsSecret(canAttack) or IsSecret(dead) then return false end
    if not canAttack or dead then return nil end
    local target = np .. "target"
    local exists = UnitExists(target)
    if IsSecret(exists) then return false end
    if not exists then return nil end
    for _, u in ipairs(units) do
        local same = UnitIsUnit(target, u)
        if IsSecret(same) then return false end
        if same then return u end
    end
end

local function CountMobs()
    stats.plates, stats.secret, stats.counted = 0, 0, 0
    if not IsInGroup() then wipe(counts) return end
    local units = GroupUnits()
    local new = {}
    for i = 1, 40 do
        local np = "nameplate" .. i
        local exists = UnitExists(np)
        if exists and not IsSecret(exists) then
            stats.plates = stats.plates + 1
            local ok, targeted = pcall(TargetedUnit, np, units)
            if not ok or targeted == false then
                stats.secret = stats.secret + 1
            elseif targeted then
                new[targeted] = (new[targeted] or 0) + 1
                stats.counted = stats.counted + 1
            end
        end
    end
    -- Keep the previous counts if nothing could be read, rather than blanking the badges.
    if stats.plates > 0 and stats.secret == stats.plates then return end
    wipe(counts)
    for u, n in pairs(new) do counts[u] = n end
end

local UNIT_FRAMES = {
    player = "PlayerFrame",
    party1 = "PartyMemberFrame1", party2 = "PartyMemberFrame2",
    party3 = "PartyMemberFrame3", party4 = "PartyMemberFrame4",
}

local function UpdateBadges()
    CountMobs()
    for unit, name in pairs(UNIT_FRAMES) do
        local f = _G[name]
        if f then ShowBadge(f, unit) end
    end
    -- Blizzard raid-style frames (party and raid)
    for i = 1, 5 do
        local f = _G["CompactPartyFrameMember" .. i]
        if f then ShowBadge(f, f.displayedUnit or f.unit) end
    end
    for i = 1, 40 do
        local f = _G["CompactRaidFrame" .. i]
        if f then ShowBadge(f, f.displayedUnit or f.unit) end
    end
    for g = 1, 8 do
        for m = 1, 5 do
            local f = _G["CompactRaidGroup" .. g .. "Member" .. m]
            if f then ShowBadge(f, f.displayedUnit or f.unit) end
        end
    end
end

local lastHealth
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("UNIT_COMBAT")
frame:RegisterUnitEvent("UNIT_HEALTH", "player")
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
    elseif event == "UNIT_POWER_UPDATE" then
        if ... == "player" then CheckMana() end
    end
end)

local elapsedSum = 0
frame:SetScript("OnUpdate", function(_, elapsed)
    if IsFalling() then lastFalling = GetTime() end
    elapsedSum = elapsedSum + elapsed
    if elapsedSum >= 0.3 then
        elapsedSum = 0
        UpdateBadges()
    end
end)

SLASH_HOLYSHIT1 = "/holyshit"
SlashCmdList["HOLYSHIT"] = function(msg)
    local cost = HealCost()
    if msg == "debug" then
        print(("|cff00ff00Holyshit|r mobs: %d nameplates, %d unreadable, %d counted"):format(stats.plates, stats.secret, stats.counted))
        return
    end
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
