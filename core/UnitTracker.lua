PTUtil.SetEnvironment(Puppeteer)
local _G = getfenv(0)

UnitTrackerFrame = CreateFrame("Frame", "PTUnitTrackerFrame", UIParent)

local util = PTUtil
local GetTime = GetTime

local TRACKING_EVAL_INTERVAL = 1.25
local RANGE_MIN_DIST = 20
local RANGE_MAX_DIST = 60
local SIGHT_MAX_DIST = 80
local DISTANCE_UPDATE_INTERVAL = 0.1
local SIGHT_UPDATE_INTERVAL = 0.1

local AllUnits = util.AllUnits

local distanceTrackedUnits = {}
local sightTrackedUnits = {}
local preciseDistance = util.CanClientGetPreciseDistance()
local sightTrackingEnabled = util.CanClientSightCheck()
local nextRangeUpdate = GetTime() + 0.6
local nextSightUpdate = GetTime() + 0.6
if not preciseDistance then
    nextRangeUpdate = nextRangeUpdate + 99999999 -- Effectively disable updates
end
if not sightTrackingEnabled then
    nextSightUpdate = nextSightUpdate + 99999999
end

-- The units to evaluate, a few each frame, so each is evaluated once per interval without a raid's worth in one frame
local evalUnits = {}
local evalIndex = 0
local evalOwed = 0
-- The units the running evaluation has found to need close tracking. They're tracked once it completes.
local nextDistanceUnits = {}
local nextSightUnits = {}
local lastScan = GetTime()
local startTime = GetTime() + 0.5

function LoadTrackingOptions()
    local opts = PTOptions.Tracking
    TRACKING_EVAL_INTERVAL = opts.EvaluateInterval
    RANGE_MIN_DIST = opts.MinDistanceTracking
    RANGE_MAX_DIST = opts.MaxDistanceTracking
    SIGHT_MAX_DIST = opts.MaxSightTracking
    DISTANCE_UPDATE_INTERVAL = opts.DistanceUpdateInterval
    SIGHT_UPDATE_INTERVAL = opts.SightUpdateInterval
end

-- The number of units due for evaluation after the elapsed time, at most all of them
local function takeEvalsDue(elapsed)
    local count = table.getn(evalUnits)
    local owed = TRACKING_EVAL_INTERVAL > 0 and evalOwed + (count * elapsed / TRACKING_EVAL_INTERVAL) or count
    if owed > count then
        owed = count
    end
    local due = math.floor(owed)
    evalOwed = owed - due
    return due
end

local function clearArray(array)
    for i = table.getn(array), 1, -1 do
        array[i] = nil
    end
    table.setn(array, 0)
end

local function startEvaluation()
    local units = evalUnits
    clearArray(units)
    evalIndex = 0
    if PTGuidRoster then
        for guid in pairs(PTUnit.GetAllUnits()) do
            table.insert(units, guid)
        end
    else
        for _, unit in ipairs(AllUnits) do
            table.insert(units, unit)
        end
    end
end

local function finishEvaluation()
    local UnitFrames = UnitFrames
    local prevDistanceUnits, prevSightUnits = distanceTrackedUnits, sightTrackedUnits
    distanceTrackedUnits, sightTrackedUnits = nextDistanceUnits, nextSightUnits
    for _, unit in ipairs(prevSightUnits) do
        for ui in UnitFrames(unit) do
            ui:UpdateSight()
        end
    end
    clearArray(prevDistanceUnits)
    clearArray(prevSightUnits)
    nextDistanceUnits, nextSightUnits = prevDistanceUnits, prevSightUnits
end

function RunTrackingScan()
    local UnitFrames = UnitFrames
    local time = GetTime()
    if time < startTime then
        return
    end
    local elapsed = time - lastScan
    lastScan = time

    if evalIndex >= table.getn(evalUnits) then
        startEvaluation()
    end
    for _ = 1, takeEvalsDue(elapsed) do
        evalIndex = evalIndex + 1
        local unit = evalUnits[evalIndex]
        if PTUnit.GetAllUnits()[unit] then -- The unit may have left since the evaluation started
            EvaluateTracking(unit)
        end
        if evalIndex >= table.getn(evalUnits) then
            finishEvaluation()
            break
        end
    end

    if time > nextRangeUpdate then
        nextRangeUpdate = time + DISTANCE_UPDATE_INTERVAL
        for _, unit in ipairs(distanceTrackedUnits) do
            local cache = PTUnit.GetCached(unit)
            if cache and cache:UpdateDistance() then
                for ui in UnitFrames(unit) do
                    ui:UpdateRange()
                end
            end
        end
    end

    if time > nextSightUpdate then
        nextSightUpdate = time + SIGHT_UPDATE_INTERVAL
        for _, unit in ipairs(sightTrackedUnits) do
            local cache = PTUnit.GetCached(unit)
            if cache and cache:UpdateSight() then
                for ui in UnitFrames(unit) do
                    ui:UpdateSight()
                end
            end
        end
    end
end

-- Adds the unit to the evaluation's array, and if it's updated on its own, to the current array too
local function trackClosely(units, nextUnits, unit, update)
    if not update then
        table.insert(nextUnits, unit)
        return
    end
    if not util.ArrayContains(nextUnits, unit) then
        table.insert(nextUnits, unit)
    end
    if not util.ArrayContains(units, unit) then
        table.insert(units, unit)
    end
end

function EvaluateTracking(unit, update)
    local UnitFrames = UnitFrames
    local cache = PTUnit.Get(unit)
    local distanceChanged = cache:UpdateDistance()
    local sightChanged = cache:UpdateSight()
    local new = cache:CheckNew()
    local dist = cache:GetDistance()
    if distanceChanged or sightChanged or new then
        for ui in UnitFrames(unit) do
            if distanceChanged or new then
                ui:UpdateRange()
            end
            if sightChanged or new then
                ui:UpdateSight()
            end
        end
    end
    if cache:UpdatePVP() then
        for ui in UnitFrames(unit) do
            ui:UpdatePVP()
        end
    end
    local isTarget = UnitIsUnit(unit, "target")
    if PTGuidRoster then
        unit = PTGuidRoster.ResolveUnitGuid(unit)
    end
    -- Only closely track units that are close to the range threshold
    if isTarget or (dist <= RANGE_MAX_DIST and dist >= RANGE_MIN_DIST) then
        trackClosely(distanceTrackedUnits, nextDistanceUnits, unit, update)
    end
    if sightTrackingEnabled and (isTarget or (dist > 0 and dist < SIGHT_MAX_DIST)) then
        trackClosely(sightTrackedUnits, nextSightUnits, unit, update)
    end
end

function StartUnitTracker()
    LoadTrackingOptions()
    UnitTrackerFrame:SetScript("OnUpdate", RunTrackingScan)
end