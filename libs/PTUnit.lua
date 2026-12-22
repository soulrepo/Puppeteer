-- Caches important information about units and makes the data easily readable at any time.
-- If using SuperWoW, the cache map will have GUIDs as the key instead of unit IDs.

PTUnit = {}
PTUtil.SetEnvironment(PTUnit)
local _G = getfenv(0)

local util = PTUtil
local GetAuraInfo = util.GetAuraInfo
local AllUnits = util.AllUnits
local AllRealUnits = util.AllRealUnits
local AllUnitsSet = util.AllUnitsSet
local superwow = util.IsSuperWowPresent()
local canGetAuraIDs = util.CanClientGetAuraIDs()

local compost = AceLibrary("Compost-2.0")

-- Non-instance variable
-- Key: Unit ID(Unmodded) or GUID(SuperWoW) | Value: PTUnit Instance
PTUnit.Cached = {}

PTUnit.Unit = nil

PTUnit.AurasPopulated = false
PTUnit.AurasDirty = false -- The auras may have changed since the last scan. Get rescans a dirty unit.
PTUnit.AurasVersion = 0 -- Changes when the stored auras do
PTUnit.AuraTimesChanged = false -- A timed aura was applied since the auras were stored
-- Buff/debuff entry contents: {"name", "stacks", "texture", "index", "type", "id"(SuperWoW only)}
PTUnit.Buffs = {} -- Array of all buffs
PTUnit.BuffsMap = {} -- Key: Name | Value: Array of buffs with key's name
PTUnit.BuffsIDSet = {} -- Set of currently applied buff IDs
PTUnit.Debuffs = {} -- Array of all debuffs
PTUnit.DebuffsMap = {} -- Key: Name | Value: Array of debuffs with key's name
PTUnit.DebuffsIDSet = {} -- Set of currently applied debuff IDs
PTUnit.TypedDebuffs = {} -- Key: Type | Value: Array of debuffs that are the type
PTUnit.AfflictedDebuffTypes = {} -- Set of the afflicted debuff types
PTUnit.TrackedDebuffTypes = {} -- Set of debuff types that exclude frivilous debuffs

PTUnit.HasHealingModifier = false
PTUnit.HasImportantDebuff = false

-- Only used with SuperWoW, managed in AuraTracker.lua
PTUnit.AuraTimes = {} -- Key: Aura Name | Value: {"startTime", "duration"}
PTUnit.AuraTimesByName = {}

PTUnit.DisplayPVP = false -- This is not the real PVP status of the unit, this is affected by other conditions

PTUnit.Distance = 0
PTUnit.InSight = true
PTUnit.IsNew = false

-- Identifies one build of a unit's auras. Never repeats, not even between units.
local lastAurasVersion = 0
local function nextAurasVersion()
    lastAurasVersion = lastAurasVersion + 1
    return lastAurasVersion
end

-- Non-GUID function
function CreateCaches()
    if superwow then
        Puppeteer.print("Tried to create non-SuperWoW caches while using SuperWoW!")
        return
    end
    for _, unit in ipairs(AllUnits) do
        PTUnit:New(unit)
    end
end

function UpdateGuidCaches()
    local cached = PTUnit.Cached
    local prevCached = PTUtil.CloneTableCompost(cached)
    for _, unit in ipairs(AllRealUnits) do
        local exists, guid = UnitExists(unit)
        if exists then
            if not cached[guid] then
                PTUnit:New(guid)
                Puppeteer.EvaluateTracking(unit, true)
            end
            prevCached[guid] = nil
        end
    end
    for guid, units in pairs(PTUnitProxy.GUIDCustomUnitMap) do
        if not cached[guid] then
            PTUnit:New(guid)
            for _, unit in ipairs(units) do
                Puppeteer.EvaluateTracking(unit, true)
            end
        end
        prevCached[guid] = nil
    end
    for garbageGuid, cache in pairs(prevCached) do
        cache:Dispose()
        compost:Reclaim(cache)
        cached[garbageGuid] = nil
    end
    compost:Reclaim(prevCached)
end

-- Likely never needed to be called when using GUIDs
function UpdateAllUnits()
    for _, cache in pairs(PTUnit.Cached) do
        cache:UpdateAll()
    end
end

-- Get the PTUnit by unit ID, or nil if there is none. Its auras may be out of date.
-- If using SuperWoW, GUID or unit ID is accepted.
function GetCached(unit)
    if superwow and AllUnitsSet[unit] then
        unit = PTGuidRoster.GetUnitGuid(unit)
    end
    return unit and PTUnit.Cached[unit]
end

-- Get the PTUnit by unit ID. If using SuperWoW, GUID or unit ID is accepted.
function Get(unit)
    local cache = GetCached(unit)
    if not cache then
        return PTUnit
    end
    if cache.AurasDirty then
        cache:UpdateAuras()
    end
    return cache
end

function GetAllUnits()
    return PTUnit.Cached
end

function PTUnit:New(unit)
    local obj = compost:AcquireHash("Unit", unit)
    setmetatable(obj, self)
    self.__index = self
    PTUnit.Cached[unit] = obj
    obj:AllocateAuras()
    obj.AurasPopulated = true -- To force aura fields to generate
    obj.AurasVersion = nextAurasVersion()
    obj.IsNew = true
    obj.IsSelf = UnitIsUnit(unit, "player")
    if superwow then
        obj.AuraTimes = compost:GetTable()
        obj.AuraTimesByName = compost:GetTable()
    end
    obj:UpdateAll()
    return obj
end

function PTUnit:Dispose()
    compost:Reclaim(self.Buffs, 1)
    compost:Reclaim(self.BuffsMap, 1)
    compost:Reclaim(self.BuffsIDSet)
    compost:Reclaim(self.Debuffs, 1)
    compost:Reclaim(self.DebuffsMap, 1)
    compost:Reclaim(self.DebuffsIDSet)
    compost:Reclaim(self.TypedDebuffs, 1)
    compost:Reclaim(self.AfflictedDebuffTypes)
    compost:Reclaim(self.TrackedDebuffTypes)
    util.CompostReclaim(self.AuraTimes)
    compost:Reclaim(self.AuraTimesByName)
end

function PTUnit:UpdateAll()
    self:UpdateAuras()
    self:UpdatePVP()
    self:UpdateDistance()
    self:UpdateSight()
end

-- Returns true if this unit is new, clearing its new status.
function PTUnit:CheckNew()
    if self.IsNew then
        self.IsNew = false
        return true
    end
end

function PTUnit:UpdatePVP()
    if not self.Unit then
        return
    end
    local shouldDisplay = UnitIsPVP(self.Unit) and (not util.IsReallyInInstance() or not UnitIsVisible(self.Unit))
    shouldDisplay = shouldDisplay == 1 or shouldDisplay == true
    if self.DisplayPVP ~= shouldDisplay then
        self.DisplayPVP = shouldDisplay
        return true
    end
    return false
end

function PTUnit:ShouldDisplayPVP()
    return self.DisplayPVP
end

-- Returns true if the distance changed by enough to be displayed differently
function PTUnit:UpdateDistance()
    if not self.Unit then
        return
    end
    local prevDist = self.Distance
    self.Distance = self.IsSelf and 0 or util.GetDistanceTo(self.Unit)

    return math.ceil(self.Distance) ~= math.ceil(prevDist)
end

function PTUnit:GetDistance()
    return self.Distance
end

-- Returns true if the sight state has changed
function PTUnit:UpdateSight()
    if not self.Unit then
        return
    end
    local wasInSight = self.InSight
    self.InSight = self.IsSelf or util.IsInSight(self.Unit)

    return self.InSight ~= wasInSight
end

function PTUnit:IsInSight()
    return self.InSight
end

function PTUnit:IsBeingResurrected()
    if not self.Unit then
        return false
    end
    if PTHealPredict then
        return PTHealPredict.IsBeingResurrected(self.Unit)
    end
    return Puppeteer.HealComm:UnitisResurrecting(UnitName(self.Unit))
end

function PTUnit:GetResurrectionCasts()
    if not self.Unit then
        return 0
    end
    if PTHealPredict then
        return PTHealPredict.GetResurrectionCount(self.Unit)
    end
    return Puppeteer.HealComm:UnitisResurrecting(UnitName(self.Unit)) and 1 or 0
end

function PTUnit:AllocateAuras()
    self.Buffs = compost:GetTable()
    self.BuffsMap = compost:GetTable()
    self.BuffsIDSet = compost:GetTable()
    self.Debuffs = compost:GetTable()
    self.DebuffsMap = compost:GetTable()
    self.DebuffsIDSet = compost:GetTable()
    self.TypedDebuffs = compost:GetTable()
    self.AfflictedDebuffTypes = compost:GetTable()
    self.TrackedDebuffTypes = compost:GetTable()
end

-- Aura tables have their own pool: a scan needs dozens, and taking one from Compost shifts its whole cache
local pool = {}
local poolSize = 0

local function takeTable()
    if poolSize == 0 then
        return {}
    end
    local t = pool[poolSize]
    pool[poolSize] = nil
    poolSize = poolSize - 1
    return t
end

local function giveTable(t)
    for k in pairs(t) do
        t[k] = nil
    end
    table.setn(t, 0)
    poolSize = poolSize + 1
    pool[poolSize] = t
end

-- Empties a map or array, pooling the tables in it
local function giveContents(t)
    for k, v in pairs(t) do
        giveTable(v)
        t[k] = nil
    end
    table.setn(t, 0)
end

local function clearSet(t)
    for k in pairs(t) do
        t[k] = nil
    end
end

function PTUnit:ClearAuras()
    if not self.AurasPopulated or self == PTUnit then
        return
    end
    giveContents(self.Buffs) -- The maps' arrays hold the same aura tables, so those are only pooled here
    giveContents(self.BuffsMap)
    clearSet(self.BuffsIDSet)
    giveContents(self.Debuffs)
    giveContents(self.DebuffsMap)
    clearSet(self.DebuffsIDSet)
    giveContents(self.TypedDebuffs)
    clearSet(self.AfflictedDebuffTypes)
    clearSet(self.TrackedDebuffTypes)
    self.HasHealingModifier = false
    self.AurasPopulated = false
    self.HasImportantDebuff = false
    self.AurasVersion = nextAurasVersion()
end

-- The last scan of a unit's auras, by index
local buffTextures, buffStacks, buffIDs = {}, {}, {}
local debuffTextures, debuffStacks, debuffTypes, debuffIDs = {}, {}, {}, {}

-- Whether the auras scanned are the ones already stored. Without IDs this can't be told apart, so it's always false.
local function matchesScan(auras, count, textures, stacks, ids, types)
    if table.getn(auras) ~= count then
        return false
    end
    for i = 1, count do
        local aura = auras[i]
        if not ids[i] or aura.id ~= ids[i] or aura.stacks ~= stacks[i] or aura.texture ~= textures[i]
                or (types and aura.type ~= types[i]) then
            return false
        end
    end
    return true
end

local claimedAuras = {}

-- The timed aura an aura of the ID gets, being the one that lasts the longest and isn't taken yet
local function claimAuraTime(auraTimes, time)
    local auraTime
    local highestDuration = -100
    for owner, aura in pairs(auraTimes) do
        local timeLeft = aura.endTime - time
        if not claimedAuras[aura] and timeLeft > highestDuration then
            auraTime = aura
            highestDuration = timeLeft
        end
    end
    if auraTime then
        claimedAuras[auraTime] = 1
    end
    return auraTime
end

local function storeAura(auras, map, idSet, name, index, texture, stacks, type, id, time)
    local aura = takeTable()
    aura.name = name
    aura.index = index
    aura.texture = texture
    aura.stacks = stacks
    aura.type = type
    aura.id = id
    aura.time = time
    if not map[name] then
        map[name] = takeTable()
    end
    if id ~= nil then
        idSet[id] = true
    end
    table.insert(map[name], aura)
    table.insert(auras, aura)
    return aura
end

-- Rescans the unit's auras. If they're the same as before, the stored ones and their version are kept.
function PTUnit:UpdateAuras()
    local unit = self.Unit

    if not unit then
        return
    end
    self.AurasDirty = false

    Puppeteer.StartTiming("PTUnitAuraUpdate")

    if not UnitExists(unit) then
        self:ClearAuras()
        Puppeteer.EndTiming("PTUnitAuraUpdate")
        return
    end

    local buffCount = 0
    for index = 1, 32 do
        local texture, stacks, id = UnitBuff(unit, index)
        if not texture then
            break
        end
        buffCount = index
        buffTextures[index], buffStacks[index], buffIDs[index] = texture, stacks, id
    end
    local debuffCount = 0
    for index = 1, 16 do
        local texture, stacks, type, id = UnitDebuff(unit, index)
        if not texture then
            break
        end
        debuffCount = index
        debuffTextures[index], debuffStacks[index], debuffTypes[index], debuffIDs[index] = texture, stacks, type or "", id
    end

    if self.AurasPopulated and not self.AuraTimesChanged
            and matchesScan(self.Buffs, buffCount, buffTextures, buffStacks, buffIDs)
            and matchesScan(self.Debuffs, debuffCount, debuffTextures, debuffStacks, debuffIDs, debuffTypes) then
        Puppeteer.EndTiming("PTUnitAuraUpdate")
        return
    end
    self:ClearAuras()
    self.AuraTimesChanged = false
    self.AurasVersion = nextAurasVersion()

    local time = GetTime()
    local auraTimes = self.AuraTimes
    for index = 1, buffCount do
        local id = buffIDs[index]
        local name, type = GetAuraInfo(unit, index, "Buff", id)
        if PuppeteerSettings.TrackedHealingBuffs[name] then
            self.HasHealingModifier = true
        end
        storeAura(self.Buffs, self.BuffsMap, self.BuffsIDSet, name, index, buffTextures[index], buffStacks[index], type, id,
            id and auraTimes[id] and claimAuraTime(auraTimes[id], time) or nil)
    end

    local typedDebuffs = self.TypedDebuffs -- Dispellable debuffs
    for index = 1, debuffCount do
        local id = debuffIDs[index]
        local type = debuffTypes[index]
        local name = GetAuraInfo(unit, index, "Debuff", id)
        if PuppeteerSettings.TrackedHealingDebuffs[name] then
            self.HasHealingModifier = true
        end
        if PuppeteerSettings.ImportantDebuffs[name] then
            self.HasImportantDebuff = true
        end
        local debuff = storeAura(self.Debuffs, self.DebuffsMap, self.DebuffsIDSet, name, index, debuffTextures[index],
            debuffStacks[index], type, id, id and auraTimes[id] and claimAuraTime(auraTimes[id], time) or nil)
        if type ~= "" then
            self.AfflictedDebuffTypes[type] = 1
            if not PuppeteerSettings.IgnoredDispellableDebuffs[name] then
                self.TrackedDebuffTypes[type] = 1
            end
            if not typedDebuffs[type] then
                typedDebuffs[type] = takeTable()
            end
            table.insert(typedDebuffs[type], debuff)
        end
    end
    self.AurasPopulated = true
    util.ClearTable(claimedAuras)
    Puppeteer.EndTiming("PTUnitAuraUpdate")
end

function PTUnit:HasBuff(name)
    return self.BuffsMap[name] ~= nil
end

-- SuperWoW/Turtle WoW only
function PTUnit:HasBuffID(id)
    return self.BuffsIDSet[id] ~= nil
end

-- Looks for ID if SuperWoW/Turtle WoW is present, otherwise searches by name
function PTUnit:HasBuffIDOrName(id, name)
    if canGetAuraIDs then
        return self:HasBuffID(id)
    end
    return self:HasBuff(name)
end

function PTUnit:HasDebuff(name)
    return self.DebuffsMap[name] ~= nil
end

-- SuperWoW/Turtle WoW only
function PTUnit:HasDebuffID(id)
    return self.DebuffsIDSet[id] ~= nil
end

-- Looks for ID if SuperWoW/Turtle WoW is present, otherwise searches by name
function PTUnit:HasDebuffIDOrName(id, name)
    if canGetAuraIDs then
        return self:HasDebuffID(id)
    end
    return self:HasDebuff(name)
end

function PTUnit:HasDebuffType(type)
    return self.AfflictedDebuffTypes[type]
end

function PTUnit:HasTrackedDebuffType(type)
    return self.TrackedDebuffTypes[type]
end

-- Returns the first buff with the provided name
function PTUnit:GetBuff(name)
    if not self:HasBuff(name) then
        return
    end
    return self.BuffsMap[name][1]
end

-- Returns the table of all buffs with the provided name
function PTUnit:GetBuffs(name)
    return self.BuffsMap[name]
end

function PTUnit:GetDebuff(name)
    if not self:HasDebuff(name) then
        return
    end
    return self.DebuffsMap[name][1]
end

function PTUnit:GetDebuffs(name)
    return self.DebuffsMap[name]
end

function PTUnit:ApplyTimedAura(spellName, spellID, owner, duration, isNampower)
    if not self.AuraTimes[spellID] then
        self.AuraTimes[spellID] = compost:GetTable()
    end
    if not self.AuraTimesByName[spellName] then
        self.AuraTimesByName[spellName] = compost:GetTable()
    end
    duration = duration or 0
    local time = GetTime()
    local entry = compost:AcquireHash(
        "startTime", time,
        "endTime", time + duration,
        "duration", duration,
        "owner", owner,
        "ownerName", UnitName(owner),
        "nampower", isNampower ~= nil and isNampower ~= false
    )
    if self.AuraTimes[spellID][owner] then
        compost:Reclaim(self.AuraTimes[spellID][owner])
    end
    self.AuraTimes[spellID][owner] = entry
    self.AuraTimesByName[spellName] = entry

    self.AurasDirty = true
    self.AuraTimesChanged = true
    for ui in Puppeteer.UnitFrames(self.Unit) do
        Puppeteer.QueueAuras(ui)
    end
end

function PTUnit:GetAuraTimeRemaining(name)
    if not superwow then
        return
    end
    local auraTime = self.AuraTimesByName[name]
    if not auraTime then
        return
    end
    return auraTime.startTime - GetTime() + auraTime.duration
end