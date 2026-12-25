-- Collects what changed on the units as events arrive, and redraws each unit frame once, in the OnUpdate that follows
-- before the frame is drawn. A raid sends hundreds of events in one frame, many of them for the same unit.

PTUtil.SetEnvironment(Puppeteer)
local _G = getfenv(0)
local util = PTUtil

local queue = CreateFrame("Frame", "PTUpdateQueue")
queue:Hide()

local dirtyUIs = {} -- Set of unit frames with something to redraw
local groupDirty = false
local tooltipDirty = false

function QueueAuras(ui)
    ui.aurasDirty = true
    dirtyUIs[ui] = true
    queue:Show()
end

function QueueHealth(ui)
    ui.healthDirty = true
    dirtyUIs[ui] = true
    queue:Show()
end

function QueuePower(ui)
    ui.powerDirty = true
    dirtyUIs[ui] = true
    queue:Show()
end

function QueueGroupCheck()
    groupDirty = true
    queue:Show()
end

function QueueSpellsTooltip()
    tooltipDirty = true
    queue:Show()
end

function RunUpdateQueue()
    queue:Hide()
    if groupDirty then -- First, since it redraws the shown unit frames itself
        groupDirty = false
        CheckGroupThrottled()
    end
    for ui in pairs(dirtyUIs) do
        dirtyUIs[ui] = nil
        if ui.aurasDirty then
            ui:RefreshAuras()
        end
        if ui.powerDirty then
            ui:UpdatePower()
        end
        if ui.healthDirty then -- After power, since a dead unit's health redraw empties its power bar
            ui:RefreshHealth()
        end
    end
    if tooltipDirty then
        tooltipDirty = false
        ReapplySpellsTooltip()
    end
end
queue:SetScript("OnUpdate", RunUpdateQueue)

-- Makes spare aura icons for the shown unit frames, one each frame. Otherwise a fight's first auras would make hundreds
-- at once.
local STOCKED_ICONS = 6
local stocker = CreateFrame("Frame", "PTIconStocker")
stocker:Hide()
local stockIndex = 0

function StockAuraIcons()
    stockIndex = 0
    stocker:Show()
end

stocker:SetScript("OnUpdate", function()
    while true do
        stockIndex = stockIndex + 1
        local ui = AllUnitFrames[stockIndex]
        if not ui then
            stocker:Hide()
            return
        end
        if ui:IsShown() and ui:StockAura(STOCKED_ICONS) then
            stockIndex = stockIndex - 1 -- It may need more
            return
        end
    end
end)
