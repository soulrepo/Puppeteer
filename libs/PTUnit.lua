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
PTUnit.BuffsMap = {} -- Key: Name | Value: Array of buffs with key's name. Read through MapAuras.
PTUnit.BuffsIDSet = {} -- Set of currently applied buff IDs
PTUnit.Debuffs = {} -- Array of all debuffs
PTUnit.DebuffsMap = {} -- Key: Name | Value: Array of debuffs with key's name. Read through MapAuras.
PTUnit.DebuffsIDSet = {} -- Set of currently applied debuff IDs
PTUnit.MapsVersion = 0 -- The AurasVersion the maps were made from
PTUnit.AfflictedDebuffTypes = {} -- Set of the afflicted debuff types
PTUnit.TrackedDebuffTypes = {} -- Set of debuff types that exclude frivilous debuffs

PTUnit.HasHealingModifier = false
PTUnit.HasImportantDebuff = false

-- Only used with SuperWoW, managed in AuraTracker.lua
PTUnit.AuraTimes = {} -- Key: Spell ID | Value: Map of owner to {"startTime", "endTime", "duration", "owner", "own", "serial"}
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
    self.AfflictedDebuffTypes = compost:GetTable()
    self.TrackedDebuffTypes = compost:GetTable()
end

-- The maps' arrays have their own pool, since taking a table from Compost shifts its whole cache
local arrayPool = {}
local arrayPoolSize = 0

local function takeArray()
    if arrayPoolSize == 0 then
        return {}
    end
    local array = arrayPool[arrayPoolSize]
    arrayPool[arrayPoolSize] = nil
    arrayPoolSize = arrayPoolSize - 1
    return array
end

local function clearArray(array)
    for i = table.getn(array), 1, -1 do
        array[i] = nil
    end
    table.setn(array, 0)
end

local function clearSet(set)
    for k in pairs(set) do
        set[k] = nil
    end
end

-- Pooled auras keep their fields. Whoever takes one sets them all.
local auraPool = {}
local auraPoolSize = 0

local function giveAura(aura)
    auraPoolSize = auraPoolSize + 1
    auraPool[auraPoolSize] = aura
end

local function takeAura()
    if auraPoolSize == 0 then
        return {}
    end
    local aura = auraPool[auraPoolSize]
    auraPool[auraPoolSize] = nil
    auraPoolSize = auraPoolSize - 1
    return aura
end

local function giveAuras(auras)
    for i = 1, table.getn(auras) do
        giveAura(auras[i])
    end
    clearArray(auras)
end

function PTUnit:ClearAuras()
    if not self.AurasPopulated or self == PTUnit then
        return
    end
    giveAuras(self.Buffs)
    clearSet(self.BuffsIDSet)
    giveAuras(self.Debuffs)
    clearSet(self.DebuffsIDSet)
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

-- Whether the stored aura is the one scanned at the index. Without IDs this can't be told, so it's always false.
local function isScanned(aura, index, textures, stacks, ids, types)
    local id = ids[index]
    return id and aura.id == id and aura.stacks == stacks[index] and aura.texture == textures[index]
        and (not types or aura.type == types[index])
end

local storedAuras = {}

-- Makes the stored auras the ones scanned, keeping those that are still on the unit. Returns whether any differed.
local function storeScan(auras, idSet, unit, kind, count, textures, stacks, ids, types)
    local storedCount = table.getn(auras)
    local first = 1
    while first <= count and first <= storedCount
            and isScanned(auras[first], first, textures, stacks, ids, types) do
        first = first + 1
    end
    if first > count and first > storedCount then
        return false
    end

    for i = first, storedCount do
        storedAuras[i] = auras[i]
        auras[i] = nil
    end
    local nextStored = first
    for index = first, count do
        local aura
        for i = nextStored, storedCount do
            if isScanned(storedAuras[i], index, textures, stacks, ids, types) then
                aura = storedAuras[i]
                for gone = nextStored, i - 1 do
                    giveAura(storedAuras[gone])
                end
                nextStored = i + 1
                break
            end
        end
        if not aura then
            local id = ids[index]
            local name, type = GetAuraInfo(unit, index, kind, id)
            aura = takeAura()
            aura.name = name
            aura.texture = textures[index]
            aura.stacks = stacks[index]
            aura.type = types and types[index] or type
            aura.id = id
            aura.time = nil
            aura.timeSerial = nil
        end
        aura.index = index
        auras[index] = aura
    end
    for i = nextStored, storedCount do
        giveAura(storedAuras[i])
    end
    for i = first, storedCount do
        storedAuras[i] = nil
    end
    table.setn(auras, count)

    clearSet(idSet)
    for index = 1, count do
        local id = ids[index]
        if id then
            idSet[id] = true
        end
    end
    return true
end

local claimedTimes = {}

-- Gives each aura its time, being the one of its ID that lasts the longest and isn't taken yet.
-- Returns whether any aura's time differs from before.
local function claimTimes(auras, auraTimes, now)
    local changed = false
    for i = 1, table.getn(auras) do
        local aura = auras[i]
        local times = aura.id and auraTimes[aura.id]
        local claimed
        if times then
            local mostLeft = -100
            for _, time in pairs(times) do
                local left = time.endTime - now
                if left > mostLeft and not claimedTimes[time] then
                    claimed = time
                    mostLeft = left
                end
            end
            if claimed then
                claimedTimes[claimed] = true
            end
        end
        local serial = claimed and claimed.serial
        if aura.time ~= claimed or aura.timeSerial ~= serial then
            aura.time = claimed
            aura.timeSerial = serial
            changed = true
        end
    end
    return changed
end

local function hasAnyOf(auras, set)
    for i = 1, table.getn(auras) do
        if set[auras[i].name] then
            return true
        end
    end
    return false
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

    local buffs, debuffs = self.Buffs, self.Debuffs
    local buffsChanged = storeScan(buffs, self.BuffsIDSet, unit, "Buff", buffCount, buffTextures, buffStacks, buffIDs)
    local debuffsChanged = storeScan(debuffs, self.DebuffsIDSet, unit, "Debuff", debuffCount, debuffTextures, debuffStacks,
        debuffIDs, debuffTypes)
    local changed = buffsChanged or debuffsChanged or not self.AurasPopulated

    if changed or self.AuraTimesChanged then
        local auraTimes = self.AuraTimes
        if next(auraTimes) then
            local now = GetTime()
            local buffTimesChanged = claimTimes(buffs, auraTimes, now)
            local debuffTimesChanged = claimTimes(debuffs, auraTimes, now)
            changed = changed or buffTimesChanged or debuffTimesChanged
            clearSet(claimedTimes)
        end
        self.AuraTimesChanged = false
    end

    if debuffsChanged then
        local afflictedTypes, trackedTypes = self.AfflictedDebuffTypes, self.TrackedDebuffTypes
        clearSet(afflictedTypes)
        clearSet(trackedTypes)
        for index = 1, debuffCount do
            local type = debuffTypes[index]
            if type ~= "" then
                afflictedTypes[type] = 1
                if not PuppeteerSettings.IgnoredDispellableDebuffs[debuffs[index].name] then
                    trackedTypes[type] = 1
                end
            end
        end
        self.HasImportantDebuff = hasAnyOf(debuffs, PuppeteerSettings.ImportantDebuffs)
    end
    if changed then
        self.HasHealingModifier = hasAnyOf(buffs, PuppeteerSettings.TrackedHealingBuffs)
            or hasAnyOf(debuffs, PuppeteerSettings.TrackedHealingDebuffs)
        self.AurasVersion = nextAurasVersion()
    end
    self.AurasPopulated = true
    Puppeteer.EndTiming("PTUnitAuraUpdate")
end

local function mapAuras(map, auras)
    for name, array in pairs(map) do
        clearArray(array)
        arrayPoolSize = arrayPoolSize + 1
        arrayPool[arrayPoolSize] = array
        map[name] = nil
    end
    for i = 1, table.getn(auras) do
        local aura = auras[i]
        local array = map[aura.name]
        if not array then
            array = takeArray()
            map[aura.name] = array
        end
        table.insert(array, aura)
    end
end

-- Makes the maps of auras by name, unless they're up to date. Returns the map of buffs, and of debuffs.
function PTUnit:MapAuras()
    if self.MapsVersion ~= self.AurasVersion then
        self.MapsVersion = self.AurasVersion
        mapAuras(self.BuffsMap, self.Buffs)
        mapAuras(self.DebuffsMap, self.Debuffs)
    end
    return self.BuffsMap, self.DebuffsMap
end

function PTUnit:HasBuff(name)
    local buffs = self:MapAuras()
    return buffs[name] ~= nil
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
    local _, debuffs = self:MapAuras()
    return debuffs[name] ~= nil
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
    return self:GetBuffs(name)[1]
end

-- Returns the table of all buffs with the provided name
function PTUnit:GetBuffs(name)
    local buffs = self:MapAuras()
    return buffs[name]
end

function PTUnit:GetDebuff(name)
    if not self:HasDebuff(name) then
        return
    end
    return self:GetDebuffs(name)[1]
end

function PTUnit:GetDebuffs(name)
    local _, debuffs = self:MapAuras()
    return debuffs[name]
end

-- Tells one application of a timed aura from the next, as its table is reused. Never repeats, not even between units.
local lastSerial = 0
local function nextSerial()
    lastSerial = lastSerial + 1
    return lastSerial
end

function PTUnit:ApplyTimedAura(spellName, spellID, owner, duration, isNampower)
    if not self.AuraTimes[spellID] then
        self.AuraTimes[spellID] = compost:GetTable()
    end
    duration = duration or 0
    local time = GetTime()
    local entry = self.AuraTimes[spellID][owner]
    if not entry then
        entry = compost:GetTable()
        self.AuraTimes[spellID][owner] = entry
    end
    entry.startTime = time
    entry.endTime = time + duration
    entry.duration = duration
    entry.owner = owner
    entry.own = UnitIsUnit(owner, "player") and true or false
    entry.ownerName = UnitName(owner)
    entry.nampower = isNampower ~= nil and isNampower ~= false
    entry.serial = nextSerial()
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