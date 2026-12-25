PTUnitFrame = {}
PTUtil.SetEnvironment(PTUnitFrame)
PTUnitFrame.__index = PTUnitFrame
local _G = getfenv(0)
local PT = Puppeteer
local util = PTUtil
local colorize = util.Colorize

PTUnitFrame.owningGroup = nil

PTUnitFrame.unit = nil
PTUnitFrame.isCustomUnit = false
PTUnitFrame.guidUnit = nil -- Used for custom units

PTUnitFrame.rootContainer = nil -- Contains the main container and the overlay
PTUnitFrame.overlayContainer = nil -- Contains elements that should not be affected by opacity
PTUnitFrame.container = nil -- Most elements are contained in this
PTUnitFrame.nameText = nil
PTUnitFrame.healthBar = nil
PTUnitFrame.incomingHealthBar = nil
PTUnitFrame.incomingDirectHealthBar = nil
PTUnitFrame.healthText = nil
PTUnitFrame.missingHealthText = nil
PTUnitFrame.incomingHealText = nil
PTUnitFrame.powerBar = nil
PTUnitFrame.powerText = nil
PTUnitFrame.roleIcon = nil
PTUnitFrame.button = nil
PTUnitFrame.auraPanel = nil
PTUnitFrame.scrollingDamageFrame = nil -- Unimplemented
PTUnitFrame.scrollingHealFrame = nil -- Unimplemented
PTUnitFrame.auraIconPool = {} -- array: {"frame", "icon", "stackText"}
PTUnitFrame.auraButtonPool = {}
PTUnitFrame.auraButtons = {}
PTUnitFrame.buffIcons = {} -- array: {"frame", "icon", "stackText", "button"}
PTUnitFrame.debuffIcons = {}

PTUnitFrame.targetOutline = nil

PTUnitFrame.targeted = false

PTUnitFrame.flashTexture = nil -- {"frame", "texture"}
PTUnitFrame.flashTime = 0
PTUnitFrame.lastHealthPercent = 0

PTUnitFrame.incomingHealing = 0
PTUnitFrame.incomingDirectHealing = 0

PTUnitFrame.hovered = false
PTUnitFrame.pressed = false

PTUnitFrame.distanceText = nil
PTUnitFrame.lineOfSightIcon = nil -- map: {"frame", "icon"}

PTUnitFrame.inRange = true
PTUnitFrame.distance = 0
PTUnitFrame.inSight = true

PTUnitFrame.fakeStats = {} -- Used for displaying a fake party/raid

function PTUnitFrame:New(unit, isCustomUnit)
    local obj = setmetatable({unit = unit, isCustomUnit = isCustomUnit, auraIconPool = {}, auraButtonPool = {}, 
        auraButtons = {}, buffIcons = {}, debuffIcons = {}, fakeStats = PTUnitFrame.GenerateFakeStats()}, self)
    return obj
end

local fakeNames = {"Leeroyjenkins", "Realsigred", "Appledog", "Exdraclespy", "Dieghostt", "Olascoli", "Yaijin", 
    "Geroya", "Artemyz", "Nomeon", "Orinnberry", "Hoppetosse", "Deathell", "Jackbob", "Luscita", "Healpiggies", 
    "Pamara", "Merauder", "Onetwofree", "Biggly", "Drexx", "Grassguzzler", "Thebackup", "Steaktank", "Fshoo", 
    "Bovinebill", "Rawtee", "Aylin", "Sneeziesnorf", "Dreak", "Jordin", "Evilkillers", "Xathas", "Linkado", 
    "Smiteknight", "Rollnmbqs", "Viniss", "Rinnegon", "Elfdefense", "Foxtau", "Tombdeath", "Myhawk", "Numnumcat", 
    "Laudead", "Esatto", "Boffin", "Tikomo", "Huddletree", "Butterboy", "Bolgrand", "Ginius", "Exulthiuss", 
    "Xplol", "Wheeliebear", "Pimenton", "Meditating", "Qyroth", "Lazhar", "Rookon", "Eiris", "Padren", 
    "Erazergus", "Scarlatina", "Holdrim", "Soulbane", "Debilitated", "Doorooid", "Palefire", "Tellarna", 
    "Breathofwing", "Chillaf", "Hulena", "Hyperiann", "Bluebeam", "Daevana", "Adriena", "Aeywynn", "Bluaa", 
    "Chadd", "Leutry", "Mouzer", "Qiner"}
function PTUnitFrame.GenerateFakeStats()

    local name = fakeNames[math.random(table.getn(fakeNames))]

    local class = util.GetRandomClass()

    local currentHealth
    local maxHealth = math.random(100, 5000)
    if math.random(10) > 3 then
        currentHealth = math.random(1, maxHealth)
    elseif math.random(8) == 1 then
        currentHealth = 0
    else
        currentHealth = maxHealth
    end

    local maxPower = math.random(100, 5000)
    if util.ClassPowerTypes[class] ~= "mana" then
        maxPower = 100
    end
    local currentPower = math.random(1, maxPower)

    local debuffType
    local trackedDebuffCount = table.getn(PuppeteerSettings.TrackedDebuffTypes)
    if trackedDebuffCount > 0 then
        if math.random(1, 10) == 1 then
            debuffType = PuppeteerSettings.TrackedDebuffTypes[math.random(trackedDebuffCount)]
        end
    end

    local raidMark
    if math.random(10) == 1 then
        raidMark = math.random(8)
    end

    local online = not (math.random(12) == 1)

    local fakeStats = {
        name = name,
        class = class, 
        currentHealth = currentHealth, 
        maxHealth = maxHealth,
        currentPower = currentPower,
        maxPower = maxPower,
        debuffType = debuffType,
        raidMark = raidMark,
        online = online}
    return fakeStats
end

function PTUnitFrame:GetUnit()
    return self.unit
end

function PTUnitFrame:GetResolvedUnit()
    return not self.isCustomUnit and self.unit or self.guidUnit
end

function PTUnitFrame:GetRootContainer()
    return self.rootContainer
end

function PTUnitFrame:GetContainer()
    return self.container
end

function PTUnitFrame:Show(noUpdate)
    self.container:Show()
    self.rootContainer:Show()
    if not noUpdate then
        self:UpdateAll()
    end
end

function PTUnitFrame:Hide()
    if not self:IsFake() then
        self.container:Hide()
        self.rootContainer:Hide()
    end
end

function PTUnitFrame:IsShown()
    return self.rootContainer:IsShown()
end

function PTUnitFrame:SetOwningGroup(group)
    self.owningGroup = group
    self:Initialize()
    self:GetRootContainer():SetParent(group:GetContainer())
end

function PTUnitFrame:RegisterClicks()
    local buttons = PTOptions.CastWhen == "Mouse Up" and util.GetUpButtons() or util.GetDownButtons()
    self.button:RegisterForClicks(unpack(buttons))
    for _, button in ipairs(self.auraButtons) do
        button:RegisterForClicks(unpack(buttons))
    end
end

-- Same as UpdateAll, but keeps the auras and health that are already displayed correctly
function PTUnitFrame:Refresh()
    self:RefreshAuras()
    self:RefreshHealth()
    self:UpdatePower()
    self:UpdateRange()
    self:UpdateSight()
    self:EvaluateTarget()
    self:UpdateOutline()
    self:UpdateRaidMark()
    self:UpdatePVP()
end

function PTUnitFrame:UpdateAll()
    self:UpdateAuras()
    self:UpdateHealth()
    self:UpdatePower()
    self:UpdateRange()
    self:UpdateSight()
    self:EvaluateTarget()
    self:UpdateOutline()
    self:UpdateRaidMark()
    self:UpdatePVP()
end

-- Sets the text of a font string whose text is only set through this
local function setText(fontString, text)
    if fontString.shownText ~= text then
        fontString.shownText = text
        fontString:SetText(text)
    end
end

function PTUnitFrame:GetShowDistanceThreshold()
    local threshold = self:GetProfile().ShowDistanceThreshold
    return self:IsEnemy() and threshold.Hostile or threshold.Friendly
end

function PTUnitFrame:GetOutOfRangeThreshold()
    local threshold = self:GetProfile().OutOfRangeThreshold
    return self:IsEnemy() and threshold.Hostile or threshold.Friendly
end

function PTUnitFrame:UpdateRange()
    local wasInRange = self.inRange
    self.distance = self:GetCache():GetDistance()
    self.inRange = math.ceil(self.distance) < self:GetOutOfRangeThreshold()
    if wasInRange ~= self.inRange then
        self:UpdateOpacity()
    end

    self:UpdateRangeText()
end

function PTUnitFrame:UpdateSight()
    self.inSight = self:GetCache():IsInSight()
    local frame = self.lineOfSightIcon.frame
    if frame:IsShown() ~= self.inSight then
        local dist = math.ceil(self.distance)
        if not self.inSight and (dist < 80 or UnitIsUnit(self.unit, "target")) then
            frame:Show()
        else
            frame:Hide()
        end
    end
end

local preciseDistance = util.CanClientGetPreciseDistance()
function PTUnitFrame:UpdateRangeText()
    local dist = math.ceil(self.distance)
    local distanceText = self.distanceText
    local text = ""
    if dist >= (preciseDistance and self:GetShowDistanceThreshold() or 28) and dist < 9999 then
        local r, g, b
        if dist > 80 then
            r, g, b = 0.75, 0.75, 0.75
        elseif dist >= self:GetOutOfRangeThreshold() then
            r, g, b = 1, 0.3, 0.3
        else
            r, g, b = 1, 0.6, 0
        end

        if preciseDistance then
            text = text..colorize(dist.." yd", r, g, b)
        else
            if dist < 28 then
                text = text..colorize("<"..dist.." yd", r, g, b)
            else
                text = text..colorize("28+ yd", r, g, b)
            end
        end
    end
    setText(distanceText, text)
end

function PTUnitFrame:GetOpacity(currentHealth, maxHealth)
    local profile = self:GetProfile()
    local alpha = 1
    if not self.inRange then
        alpha = alpha * (profile.OutOfRangeOpacity / 100)
    end
    if profile.AlertPercent < math.ceil((currentHealth / maxHealth) * 100) and 
            not next(self:GetAfflictedDebuffTypes()) then
        alpha = alpha * (profile.NotAlertedOpacity / 100)
    end
    return alpha
end

function PTUnitFrame:UpdateOpacity(currentHealth, maxHealth)
    local alpha = self:GetOpacity(currentHealth or self:GetCurrentHealth(), maxHealth or self:GetMaxHealth())
    self.shownOpacity = alpha
    self.container:SetAlpha(alpha)
end

-- Evaluate if the unit of this frame is the target and update the target outline if the state has changed
function PTUnitFrame:EvaluateTarget()
    if self.unit == "target" then -- "target" frames should not show a border since it's obvious they're the target
        return
    end
    local wasTargeted = self.targeted
    self.targeted = UnitIsUnit(self.unit, "target")
    if self.targeted ~= wasTargeted then
        self:UpdateOutline()
    end
end

function PTUnitFrame:UpdateOutline()
    local aggro = self:HasAggro()
    local targeted = self.targeted

    local r, g, b
    if aggro and targeted then
        r, g, b  = 1, 0.6, 0.5
    elseif aggro then
        r, g, b = 1, 0, 0
    elseif targeted then
        r, g, b = 1, 1, 0.85
    end

    self:SetOutlineColor(r, g, b)
end

function PTUnitFrame:SetOutlineColor(r, g, b)
    if r then
        self.targetOutline:Show()
        self.targetOutline:SetBackdropBorderColor(r, g, b, 0.75)
    else
        self.targetOutline:Hide()
    end
end

function PTUnitFrame:UpdateRaidMark()
    local unit = self:GetResolvedUnit()
    local fake = self:IsFake()
    if not unit and not fake then
        self.raidMarkIcon.frame:Hide()
        return
    end

    if unit == "target" and not UnitExists("target") then
        self.raidMarkIcon.frame:Hide()
        return
    end

    local markIndex
    if fake then
        markIndex = self.fakeStats.raidMark
    else
        markIndex = GetRaidTargetIndex(unit)
    end
    if not markIndex then
        self.raidMarkIcon.frame:Hide()
        return
    end
    SetRaidTargetIconTexture(self.raidMarkIcon.icon, markIndex)
    self.raidMarkIcon.frame:Show()
end

function PTUnitFrame:UpdatePVP()
    if UnitIsPVP(self.unit) and (not util.IsReallyInInstance() or not UnitIsVisible(self.unit)) then
        local faction = UnitFactionGroup(self.unit)
        if faction == "Alliance" then
            self.pvpIcon.icon:SetTexture("Interface\\TargetingFrame\\UI-PVP-Alliance")
        elseif faction == "Horde" then
            self.pvpIcon.icon:SetTexture("Interface\\TargetingFrame\\UI-PVP-Horde")
        else
            self.pvpIcon.icon:SetTexture("Interface\\TargetingFrame\\UI-PVP-FFA")
        end
        self.pvpIcon.frame:Show()
    else
        self.pvpIcon.frame:Hide()
    end
end

function PTUnitFrame:Flash()
    local FLASH_TIME = 0.15
    local START_OPACITY = self:GetProfile().FlashOpacity / 100

    self.flashTime = FLASH_TIME
    local frame = self.flashTexture.frame
    frame:Show()
    frame:SetAlpha(START_OPACITY)

    frame.flashTime = FLASH_TIME
    frame.startOpacity = START_OPACITY

    if not frame:GetScript("OnUpdate") then
        frame:SetScript("OnUpdate", PTUnitFrame.Flash_OnUpdate)
    end
end

function PTUnitFrame.Flash_OnUpdate()
    local frame = this
    local self = frame.unitFrame
    local FLASH_TIME = frame.flashTime
    local START_OPACITY = frame.startOpacity
    self.flashTime = self.flashTime - arg1
    frame:SetAlpha(START_OPACITY - (((FLASH_TIME - self.flashTime) / FLASH_TIME) * START_OPACITY))

    if self.flashTime <= 0 then
        frame:Hide()
        frame:SetScript("OnUpdate", nil)
    end
end

-- If direct healing is nil, it will be assumed that all the incoming healing is direct healing
function PTUnitFrame:SetIncomingHealing(incomingHealing, incomingDirectHealing)
    self.incomingHealing = incomingHealing
    self.incomingDirectHealing = incomingDirectHealing or incomingHealing
    self:UpdateHealth()
end

-- Redraws the health if the incoming healing or anything else of it is out of date
function PTUnitFrame:RefreshIncomingHealing()
    if PTHealPredict then
        local _, guid = UnitExists(self:GetUnit())
        local healing, directHealing = PTHealPredict.GetIncomingHealing(guid)
        if healing == self.incomingHealing and (directHealing or healing) == self.incomingDirectHealing then
            self:RefreshHealth()
        else
            self:SetIncomingHealing(healing, directHealing)
        end
    else
        self:UpdateIncomingHealing()
    end
end

function PTUnitFrame:UpdateIncomingHealing()
    if PTHealPredict then
        local _, guid = UnitExists(self:GetUnit())
        self:SetIncomingHealing(PTHealPredict.GetIncomingHealing(guid))
    else
        local name = UnitName(self:GetUnit())
        self:SetIncomingHealing(Puppeteer.HealComm:getHeal(name))
    end
end

function PTUnitFrame:GetCurrentHealth()
    if self:IsFake() then
        if not self.fakeStats.online then
            return 0
        end
        return self.fakeStats.currentHealth
    end
    return UnitHealth(self.unit)
end

function PTUnitFrame:GetMaxHealth()
    if self:IsFake() then
        return self.fakeStats.maxHealth
    end
    return UnitHealthMax(self.unit)
end

function PTUnitFrame:GetCurrentPower()
    if self:IsFake() then
        return self.fakeStats.currentPower
    end
    return UnitMana(self.unit)
end

function PTUnitFrame:GetMaxPower()
    if self:IsFake() then
        return self.fakeStats.maxPower
    end
    return UnitManaMax(self.unit)
end

function PTUnitFrame:ShouldShowMissingHealth(currentHealth, maxHealth)
    local profile = self:GetProfile()
    currentHealth = currentHealth or self:GetCurrentHealth()
    if currentHealth == 0 then
        return false
    end
    local missingHealth = (maxHealth or self:GetMaxHealth()) - currentHealth
    return (missingHealth > 0 or profile.AlwaysShowMissingHealth) and profile.MissingHealthDisplay ~= "Hidden" 
                and (profile.ShowEnemyMissingHealth or not self:IsEnemy()) 
                and not UnitIsGhost(self.unit) and (UnitIsConnected(self.unit) or self:IsFake())
end

-- Used for custom colors in profiles.
-- Valid Colors:
-- "Class" - Uses the unit's class color
-- "Default" - Does not color the text
-- Array RGB - Colors the text as the RGB values
function PTUnitFrame:ColorizeText(inputText, color)
    if color == "Class" then
        local r, g, b = util.GetClassColor(self:GetClass())
        return colorize(inputText, r, g, b)
    elseif type(color) == "table" then
        return colorize(inputText, color)
    end
    return inputText
end

-- Redraws the health if what's displayed is out of date. Units that are dead, ghosts or offline are always redrawn.
function PTUnitFrame:RefreshHealth()
    local unit = self.unit
    if self.shownHealth and UnitHealth(unit) == self.shownHealth and UnitHealthMax(unit) == self.shownMaxHealth
            and UnitName(unit) == self.shownName and UnitIsConnected(unit) and not UnitIsGhost(unit) then
        local cache = self:GetCache()
        local enemy = self:IsEnemy()
        if enemy == self.shownHealthEnemy and UnitIsCharmed(unit) == self.shownCharmed
                and self:GetTrackedDebuffType(enemy) == self.shownDebuffType
                and self:GetOpacity(self.shownHealth, self.shownMaxHealth) == self.shownOpacity
                and cache:HasBuffIDOrName(5384, "Feign Death") == self.shownFeign
                and cache:HasBuffIDOrName(27827, "Spirit of Redemption") == self.shownSpirit then
            self.healthDirty = false
            return
        end
    end
    self:UpdateHealth()
end

function PTUnitFrame:UpdateHealth()
    self.healthDirty = false
    self.shownHealth = nil
    local fake = self:IsFake()
    if not UnitExists(self.unit) and not fake then
        if self.isCustomUnit or self.unit == "target" then
            setText(self.healthText, colorize(self.unit ~= "target" and "Too Far" or "", 0.7, 0.7, 0.7))
            setText(self.missingHealthText, "")
            self:SetHealthBarValue(0)
            self.powerBar:SetValue(0)
            self:UpdateOpacity()
            self:AdjustHealthPosition()
        end
        if self.unit == "target" then
            setText(self.nameText, "")
        end
        return
    end
    local profile = self:GetProfile()
    local unit = self.unit

    local fakeOnline = self.fakeStats.online
    
    local currentHealth = self:GetCurrentHealth()
    local maxHealth = self:GetMaxHealth()
    
    local unitName = self:GetName()

    self:UpdateOpacity(currentHealth, maxHealth) -- Before the bars, since it overwrites the opacity of what's in the container

    if not UnitIsConnected(unit) and (not fake or not fakeOnline) then
        setText(self.nameText, self:ColorizeText(unitName, profile.NameText.Color))
        setText(self.healthText, colorize("Offline", 0.7, 0.7, 0.7))
        setText(self.missingHealthText, "")
        self:SetHealthBarValue(0)
        self.powerBar:SetValue(0)
        self:AdjustHealthPosition()
        return
    end

    local enemy = self:IsEnemy()

    -- Set Name and its colors
    local nameText
    if self:IsPlayer() or fake then
        local r, g, b
        if profile.ShowDebuffColorsOn == "Name" and not enemy then
            r, g, b = self:GetDebuffColor()
        end
        if r then
            nameText = colorize(unitName, r, g, b)
        else
            nameText = self:ColorizeText(unitName, profile.NameText.Color)
        end
    else -- Unit is not a player
        if enemy then
            nameText = colorize(unitName, 1, 0.3, 0.3)
        else -- Unit is not an enemy
            local r, g, b
            if profile.ShowDebuffColorsOn == "Name" then
                r, g, b = self:GetDebuffColor()
            end
            if r then
                nameText = colorize(unitName, r, g, b)
            else
                nameText = unitName
            end
        end
    end
    setText(self.nameText, nameText)

    local healthText = self.healthText
    local missingHealthText = self.missingHealthText

    local showMissing

    -- Set Health Status
    if currentHealth <= 0 then -- Unit Dead
        local cache = self:GetCache()
        local text
        if cache:IsBeingResurrected() then
            if cache:GetResurrectionCasts() > 1 then
                text = colorize("DEAD", 0.8, 1, 0.8)
            else
                text = colorize("DEAD", 0.3, 1, 0.3)
            end
        else
            text = colorize("DEAD", 1, 0.3, 0.3)
        end

        -- Check for Feign Death so the healer doesn't get alarmed
        local feign = self:GetCache():HasBuffIDOrName(5384, "Feign Death")
        if feign then
            text = "Feign"
        end

        setText(healthText, text)
        setText(missingHealthText, "")
        self:SetHealthBarValue(0)
        self.powerBar:SetValue(0)
        if self.lastHealthPercent > 0 and not self:IsEnemy() then
            if not feign then
                self:Flash()
            end
            self.lastHealthPercent = 0
        end
    elseif UnitIsGhost(unit) then
        setText(healthText, colorize("Ghost", 1, 0.3, 0.3))
        setText(missingHealthText, "")
        self:SetHealthBarValue(0)
        self.powerBar:SetValue(0)
    else -- Unit Not Dead
        local text = ""
        local missingText = ""
        if profile.HealthDisplay == "Health/Max Health" then
            text = currentHealth.."/"..maxHealth
        elseif profile.HealthDisplay == "Health" then
            text = currentHealth
        elseif profile.HealthDisplay == "% Health" then
            text = math.floor((currentHealth / maxHealth) * 100).."%"
        end
        
        if profile.ShowDebuffColorsOn == "Health" then
            local r, g, b = self:GetDebuffColor()
            if r then
                text = colorize(text, r, g, b)
            end
        end
        if self.hovered then
            text = colorize(text, 1, 1, 1)
        end

        local missingHealth = math.floor(maxHealth - currentHealth)

        showMissing = self:ShouldShowMissingHealth(currentHealth, maxHealth)
        if showMissing then
            local missingHealthStr
            if profile.MissingHealthDisplay == "-Health" then
                missingHealthStr = "-"..missingHealth
            elseif profile.MissingHealthDisplay == "-% Health" then
                missingHealthStr = "-"..math.ceil((missingHealth / maxHealth) * 100).."%"
            end

            if profile.MissingHealthInline then
                if text ~= "" then
                    text = text..self:ColorizeText(" ("..missingHealthStr..")", profile.HealthTexts.Missing.Color)
                end
            else
                missingText = self:ColorizeText(missingHealthStr, profile.HealthTexts.Missing.Color)
            end
        end

        setText(healthText, text)
        setText(missingHealthText, missingText)

        self:SetHealthBarValue(currentHealth / maxHealth)
        local cache = self:GetCache()
        local spirit = cache:HasBuffIDOrName(27827, "Spirit of Redemption")
        if not fake then
            self.shownHealth = currentHealth
            self.shownMaxHealth = maxHealth
            self.shownDebuffType = self:GetTrackedDebuffType(enemy)
            self.shownFeign = cache:HasBuffIDOrName(5384, "Feign Death")
            self.shownSpirit = spirit
            self.shownName = unitName
            self.shownHealthEnemy = enemy
            self.shownCharmed = UnitIsCharmed(unit)
        end

        local healthPercent = (currentHealth / maxHealth) * 100
        if healthPercent < self.lastHealthPercent - profile.FlashThreshold and not enemy then
            self:Flash()
        end
        self.lastHealthPercent = healthPercent

        if spirit then
            setText(healthText, colorize("Spirit", 1, 0.3, 0.3))
        end
    end

    self:AdjustHealthPosition(showMissing)
end

local healthBackgrounds = {
    ["Normal"] = {0.5, 0.5, 0.5, 0.25},
    ["Low"] = {1, 0.4, 0.4, 0.25},
    ["Empty"] = {0.5, 0.5, 0.5, 0.5}
}
local greenToRedColors = {{1, 0, 0}, {1, 0.3, 0}, {1, 1, 0}, {0.6, 0.92, 0}, {0, 0.8, 0}}
function PTUnitFrame:SetHealthBarValue(value)
    local unit = self.unit
    local healthBar = self.healthBar
    local incomingHealthBar = self.incomingHealthBar
    local incomingDirectHealthBar = self.incomingDirectHealthBar
    local incomingHealText = self.incomingHealText
    local incomingHealing = self.incomingHealing
    local incomingDirectHealing = self.incomingDirectHealing
    local profile = self:GetProfile()
    local enemy = self:IsEnemy()

    healthBar:SetValue(value)

    local healthIncMaxRatio = 0
    local healthIncDirectMaxRatio = 0

    if incomingHealing > 0 then
        self.showsIncoming = true
        healthIncMaxRatio = value + (incomingHealing / self:GetMaxHealth())
        healthIncDirectMaxRatio = value + (incomingDirectHealing / self:GetMaxHealth())
        incomingHealthBar:SetValue(healthIncMaxRatio)
        incomingDirectHealthBar:SetValue(healthIncDirectMaxRatio)
        if profile.IncomingHealDisplay == "Overheal" then
            if healthIncMaxRatio > 1 then
                incomingHealText:SetText("+"..math.ceil(self:GetCurrentHealth() + incomingHealing - self:GetMaxHealth()))
                local rgb = incomingDirectHealing > 0 and profile.IncomingHealText.Color or 
                    profile.IncomingHealText.IndirectColor
                if incomingDirectHealing > 0 then
                    incomingHealText:SetTextColor(rgb[1], rgb[2], rgb[3])
                else
                    incomingHealText:SetTextColor(rgb[1], rgb[2], rgb[3])
                end
            else
                incomingHealText:SetText("")
            end
        elseif profile.IncomingHealDisplay == "Heal" then
            incomingHealText:SetText("+"..math.ceil(incomingHealing))
            local rgb = incomingDirectHealing > 0 and profile.IncomingHealText.Color or 
                    profile.IncomingHealText.IndirectColor
            if incomingDirectHealing > 0 then
                incomingHealText:SetTextColor(rgb[1], rgb[2], rgb[3])
            else
                incomingHealText:SetTextColor(rgb[1], rgb[2], rgb[3])
            end
        else
            incomingHealText:SetText("")
        end
        incomingHealthBar:SetAlpha(0.35)
        incomingDirectHealthBar:SetAlpha(0.4)
    elseif self.showsIncoming ~= false then -- No incoming healing
        self.showsIncoming = false
        incomingHealthBar:SetValue(0)
        incomingDirectHealthBar:SetValue(0)
        incomingHealText:SetText("")
    end

    local r, g, b
    
    if profile.ShowDebuffColorsOn == "Health Bar" then
        r, g, b = self:GetDebuffColor()
    end

    if UnitIsCharmed(unit) and enemy then
        r, g, b = 0.25, 0.25, 0.25
    end
    
    if r == nil then -- If there's no debuff color, proceed to normal colors
        local hbc = enemy and profile.EnemyHealthBarColor or profile.HealthBarColor
        if hbc == "Class" then
            local class = util.GetClass(unit)
            if class == nil then
                class = self.fakeStats.class
            end
            r, g, b = util.GetClassColor(class)
        elseif hbc == "Green" then
            r, g, b = 0, 0.8, 0
        elseif hbc == "Green To Red" then
            r, g, b = util.InterpolateColorsNoTable(greenToRedColors, value)
        end

        if healthIncMaxRatio > 1 then
            local brightenFactor = math.min(((healthIncMaxRatio - 1) / 4) + 1, 1.25)
            r = math.min(r * brightenFactor, 1)
            g = math.min(g * brightenFactor, 1)
            b = math.min(b * brightenFactor, 1)
        end
    end
    healthBar:SetStatusBarColor(r, g, b)

    local feign = self:GetCache():HasBuffIDOrName(5384, "Feign Death")
    local background = "Normal"
    if value == 0 and not feign then
        background = "Empty"
    elseif value < 0.3 and not enemy and not feign then
        background = "Low"
    end
    if self.shownBackground ~= background then
        self.shownBackground = background
        local color = healthBackgrounds[background]
        healthBar.background:SetTexture(color[1], color[2], color[3], color[4])
    end
end

-- Returns the dispellable debuff type that colors the unit, or nil if none. Enemies don't display debuff colors.
function PTUnitFrame:GetTrackedDebuffType(enemy)
    if enemy then
        return
    end
    local types = self:GetTrackedDebuffTypes()
    if next(types) then
        for _, trackedDebuffType in ipairs(PuppeteerSettings.TrackedDebuffTypes) do
            if types[trackedDebuffType] then
                return trackedDebuffType
            end
        end
    end
end

-- Returns the r, g, b of the current dispellable debuff color, or nil if none
function PTUnitFrame:GetDebuffColor()
    local debuffType = self:GetTrackedDebuffType(self:IsEnemy())
    if debuffType then
        local debuffTypeColor = PuppeteerSettings.DebuffTypeColors[debuffType]
        return debuffTypeColor[1], debuffTypeColor[2], debuffTypeColor[3]
    end

    local fake = self:IsFake()
    if fake and self.fakeStats.debuffType then
        local debuffTypeColor = PuppeteerSettings.DebuffTypeColors[self.fakeStats.debuffType]
        return debuffTypeColor[1], debuffTypeColor[2], debuffTypeColor[3]
    end
end

function PTUnitFrame:UpdatePower()
    self.powerDirty = false
    local profile = self:GetProfile()
    local unit = self.unit
    local powerBar = self.powerBar
    local fake = self:IsFake()
    local class = fake and self.fakeStats.class or util.GetClass(unit)
    local currentPower = self:GetCurrentPower()
    local maxPower = self:GetMaxPower()

    if not UnitExists(self.unit) and not fake then
        powerBar:SetValue(0)
        setText(self.powerText, "")
        return
    end
    
    local powerColor = fake and util.PowerColors[util.ClassPowerTypes[class or "WARRIOR"]] or util.GetPowerColor(unit)

    powerBar:SetValue(currentPower / maxPower)
    powerBar:SetStatusBarColor(powerColor[1], powerColor[2], powerColor[3])
    local text = ""
    if profile.PowerDisplay == "Power" then
        text = currentPower
    elseif profile.PowerDisplay == "Power/Max Power" then
        text = currentPower.."/"..maxPower
    elseif profile.PowerDisplay == "% Power" then
        if maxPower == 0 then
            maxPower = 1
        end
        text = math.floor((currentPower / maxPower) * 100).."%"
    end
    setText(self.powerText, text)
end

AuraTooltip = CreateFrame("GameTooltip", "PTAuraTooltip", UIParent, "GameTooltipTemplate")

local AURA_DURATION_TEXT_FLASH_THRESHOLD = 5
local AURA_DURATION_TEXT_LOW_THRESHOLD = 30
-- A map of all seconds below the flash threshold to an array of colors to interpolate
local durationTextFlashColorsRange
if util.IsSuperWowPresent() then
    local flashColorsReset = {{1, 1, 0.75}, {1, 0.7, 0.55}, {1, 0.6, 0.6}}
    local flashColors = {{1, 1, 0.25}, {1, 0.6, 0.35}, {1, 0.4, 0.4}}

    local textFlashColors = {}
    for i = 0, AURA_DURATION_TEXT_FLASH_THRESHOLD + 1 do
        textFlashColors[i] = {}
        textFlashColors[i][1] = util.InterpolateColors(flashColors, 
            (AURA_DURATION_TEXT_FLASH_THRESHOLD - i) / AURA_DURATION_TEXT_FLASH_THRESHOLD)
        textFlashColors[i][2] = util.InterpolateColors(flashColorsReset, 
        (AURA_DURATION_TEXT_FLASH_THRESHOLD - i) / AURA_DURATION_TEXT_FLASH_THRESHOLD)
    end
    durationTextFlashColorsRange = {}
    for seconds, colors in pairs(textFlashColors) do
        durationTextFlashColorsRange[seconds] = {colors[2], colors[1]}
    end
end
function PTUnitFrame:AllocateAura()
    local frame = CreateFrame("Frame", nil, self.auraPanel)
    frame.unitFrame = self
    frame:SetAlpha(self.auraPanel:GetAlpha())
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(frame)
    local component = {["frame"] = frame, ["icon"] = icon}
    frame.aura = component
    return component
end

-- Shows the border in the color, or hides it if there's none. The border is made the first time it shows.
local function setAuraBorder(component, r, g, b)
    if component.borderR == r and component.borderG == g and component.borderB == b then
        return
    end
    component.borderR, component.borderG, component.borderB = r, g, b
    local border = component.border
    if not r then
        border:Hide()
        return
    end
    if not border then
        local icon = component.icon
        border = component.frame:CreateTexture(nil, "OVERLAY")
        border:SetTexture("Interface\\Buttons\\UI-Debuff-Overlays")
        border:SetTexCoord(0.296875, 0.5703125, 0, 0.515625)
        border:SetPoint("TOPLEFT", icon, "TOPLEFT", -0.5, 0.5)
        border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0.5, -0.5)
        component.border = border
    end
    border:Show()
    border:SetVertexColor(r, g, b)
end

-- Shows the number of stacks if there's more than one. The text is made the first time it shows.
local function setAuraStacks(component, stacks, size)
    if stacks <= 1 then
        if component.stackText then
            setText(component.stackText, "")
        end
        return
    end
    local stackText = component.stackText
    if not stackText then
        stackText = component.frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        stackText:SetTextColor(1, 1, 1)
        stackText:SetPoint("CENTER", component.frame, "CENTER", 0, 0)
        component.stackText = stackText
    end
    stackText:SetFont("Fonts\\FRIZQT__.TTF", math.ceil(size * (stacks < 10 and 0.75 or 0.6)))
    setText(stackText, stacks)
end

-- Makes the duration display of an aura icon. Few auras have a known duration, so this waits for one that does.
local function allocateDuration(component)
    local frame = component.frame
    local duration = CreateFrame("Model", nil, frame, "CooldownFrameTemplate")
    duration.noCooldownCount = true
    duration:SetAllPoints()
    duration:SetAlpha(0.8)
    local durationOverlayFrame = CreateFrame("Frame", nil, frame)
    durationOverlayFrame:SetFrameLevel(durationOverlayFrame:GetFrameLevel() + 1)
    durationOverlayFrame:SetAllPoints()
    durationOverlayFrame:SetAlpha(frame:GetAlpha())
    local durationText = durationOverlayFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    durationText:SetPoint("BOTTOMLEFT", durationOverlayFrame, "BOTTOMLEFT", 0, 0)
    durationText.SetSeconds = function(self, seconds)
        if self.seconds == seconds then
            return
        end
        self.seconds = seconds
        if seconds == nil then
            self:SetText("")
            return
        end
        self:SetText(seconds <= 60 and seconds or math.ceil(seconds / 60).."m")
        self:SetFont("Fonts\\FRIZQT__.TTF", math.ceil(frame:GetHeight() * 
            (seconds < 540 and (seconds < 10 and 0.6 or 0.45) or 0.35)), "OUTLINE")
    end
    local function setTextUpdating(updating)
        if duration.updatingText ~= updating then
            duration.updatingText = updating
            duration:SetScript("OnUpdate", updating and duration.UpdateText or nil)
        end
    end
    duration.SetTextUpdating = setTextUpdating
    duration.UpdateText = function()
        local seconds = duration.seconds
        durationText:SetSeconds(seconds)
        if seconds <= AURA_DURATION_TEXT_FLASH_THRESHOLD then -- The color changes every frame, so keep updating
            durationText:SetTextColor(
                util.InterpolateColorsNoTable(durationTextFlashColorsRange[seconds], 
                duration.secondsPrecise - seconds))
            return
        elseif seconds <= AURA_DURATION_TEXT_LOW_THRESHOLD then
            durationText:SetTextColor(1, 1, 0.25)
        else
            durationText:SetTextColor(1, 1, 1)
        end
        setTextUpdating(false)
    end
    local SetSequenceTime = duration.SetSequenceTime
    local SetAlpha = duration.SetAlpha
    local GetTime = GetTime
    local floor = math.floor
    -- Runs each frame for each icon with a timer. The model's clock runs on by itself, so it has to be set every time.
    duration:SetScript("OnUpdateModel", function()
        if duration.stopping ~= 0 then
            return
        end
        SetAlpha(duration, 0.8)
        local left = duration.endTime - GetTime()
        if left > 0 then
            SetSequenceTime(duration, 0, left * duration.sequenceRate)
            if left < duration.textFrom then
                local seconds = floor(left)
                if durationText.seconds ~= seconds or seconds <= AURA_DURATION_TEXT_FLASH_THRESHOLD then
                    -- The text has to be set in OnUpdate, otherwise it disappears for one frame
                    duration.seconds = seconds
                    duration.secondsPrecise = left
                    setTextUpdating(true)
                end
            elseif durationText.seconds ~= nil then
                durationText:SetSeconds(nil)
            end
            return
        end
        setTextUpdating(false)
        durationText:SetSeconds(nil)
        SetSequenceTime(duration, 0, 0)
    end)
    component.duration = duration
    component.durationText = durationText
end

local function stopAuraTimer(component)
    if component.timing then
        component.timing = false
        component.duration.SetTextUpdating(false)
        component.durationText:SetSeconds(nil)
        CooldownFrame_SetTimer(component.duration, 0, 0, 0)
    end
end

local function setDurationSize(component, size)
    if component.duration and component.durationSize ~= size then
        component.durationSize = size
        component.duration:SetScale(size * 0.0275)
        local durationText = component.durationText
        local seconds = durationText.seconds
        if seconds then -- The font depends on the size
            durationText.seconds = nil
            durationText:SetSeconds(seconds)
        end
    end
end

local function startAuraTimer(component, time, size)
    if not component.duration then
        allocateDuration(component)
    end
    local durationUI = component.duration
    local duration = time.duration
    component.timing = true
    setDurationSize(component, size)
    CooldownFrame_SetTimer(durationUI, time.startTime, duration, 1)
    durationUI.endTime = time.endTime
    durationUI.sequenceRate = 1000 / duration -- The sequence lasts 1000, and is played backwards

    if duration < 60 then
        durationUI.displayAt = PTOptions.ShowAuraTimesAt.Short
    elseif duration <= 60 * 2 then
        durationUI.displayAt = PTOptions.ShowAuraTimesAt.Medium
    else
        durationUI.displayAt = PTOptions.ShowAuraTimesAt.Long
    end
    durationUI.textFrom = durationUI.displayAt + 1

    -- To prevent having a frame where the duration is not updated
    durationUI.SetTextUpdating(false)
    component.durationText:SetSeconds(nil)
    util.CallWithThis(durationUI, durationUI:GetScript("OnUpdateModel"))
end

-- Get an icon from the available pool, and show it. Type is "Buff" or "Debuff".
function PTUnitFrame:GetUnusedAura(type)
    local aura
    local pool = self.auraIconPool
    if table.getn(pool) > 0 then
        aura = table.remove(pool)
    else
        aura = self:AllocateAura()
    end
    local frame = aura.frame
    if frame.auraType ~= type then
        frame.auraType = type
        frame:ClearAllPoints()
        aura.shownOffset = nil
    end
    frame:Show()
    self:GiveAuraButton(aura)
    aura.button:Show()
    return aura
end

-- Gives the icon a button, unless it still has one
function PTUnitFrame:GiveAuraButton(aura)
    if not aura.button then
        local button = self:GetUnusedAuraButton()
        button.AuraOwner = aura
        button:SetAllPoints(aura.frame)
        aura.button = button
    end
end

-- Makes an icon ahead of time if there are fewer than the count. Returns whether it did.
function PTUnitFrame:StockAura(count)
    if table.getn(self.auraIconPool) + table.getn(self.buffIcons) + table.getn(self.debuffIcons) >= count then
        return false
    end
    local aura = self:AllocateAura()
    aura.frame:Hide()
    self:GiveAuraButton(aura)
    aura.button:Hide()
    if util.IsSuperWowPresent() then
        allocateDuration(aura)
    end
    table.insert(self.auraIconPool, aura)
    return true
end

function PTUnitFrame:GetUnusedAuraButton()
    local button
    if table.getn(self.auraButtonPool) > 0 then
        button = table.remove(self.auraButtonPool, table.getn(self.auraButtonPool))
    else
        button = CreateFrame("Button", nil, self.button)
        button:RegisterForClicks(unpack(PTOptions.CastWhen == "Mouse Up" and util.GetUpButtons() or util.GetDownButtons()))
        button.unitFrame = self
        button:SetScript("OnClick", PTUnitFrame.AuraButton_OnClick)
        button:SetScript("OnMouseDown", PTUnitFrame.AuraButton_OnMouseDown)
        button:SetScript("OnMouseUp", PTUnitFrame.AuraButton_OnMouseUp)
        button:SetScript("OnEnter", PTUnitFrame.AuraButton_OnEnter)
        button:SetScript("OnLeave", PTUnitFrame.AuraButton_OnLeave)
        table.insert(self.auraButtons, button)
    end
    return button
end

function PTUnitFrame.AuraButton_OnClick()
    local ufButton = this.unitFrame.button
    if MouseIsOver(ufButton) then
        ufButton:GetScript("OnClick")()
    end
end

function PTUnitFrame.AuraButton_OnMouseDown()
    local ufButton = this.unitFrame.button
    if MouseIsOver(ufButton) then
        this:ClearAllPoints()
        this:SetAllPoints(ufButton)
        this.IsHeld = true
        ufButton:GetScript("OnMouseDown")()
    end
end

function PTUnitFrame.AuraButton_OnMouseUp()
    this:ClearAllPoints()
    this.IsHeld = nil
    if this.AuraOwner then
        this:SetAllPoints(this.AuraOwner.frame)
    else
        local this = this
        PTUtil.RunLater(function()
            this:Hide()
            
            table.insert(this.unitFrame.auraButtonPool, this)
        end)
    end
    this.unitFrame.button:GetScript("OnMouseUp")()
end

function PTUnitFrame.AuraButton_OnEnter()
    local ufButton = this.unitFrame.button
    if this.AuraOwner then
        this.unitFrame:ApplyAuraTooltip(this.AuraOwner.frame)
    end
    if MouseIsOver(ufButton) then
        ufButton:GetScript("OnEnter")()
    end
end

function PTUnitFrame.AuraButton_OnLeave()
    AuraTooltip:Hide()
    this.unitFrame.button:GetScript("OnLeave")()
end

-- Releases the icons past the count back to the icon pool
function PTUnitFrame:ReleaseAuras(icons, count)
    for i = table.getn(icons), count + 1, -1 do
        local aura = icons[i]
        icons[i] = nil
        aura.frame:Hide()
        stopAuraTimer(aura)
        aura.shownSerial = nil

        local button = aura.button
        if button.IsHeld then -- The user is currently holding it, so it's pooled once let go
            button.AuraOwner = nil
            aura.button = nil
        else
            button:Hide()
        end
        table.insert(self.auraIconPool, aura)
    end
    table.setn(icons, count)
end

-- Whether a tracked aura displays before another. Auras of the same name are ordered by index.
local trackedBuffs = PuppeteerSettings.TrackedBuffs
local function buffSorter(a, b)
    return trackedBuffs[a.name] < trackedBuffs[b.name]
end
local trackedDebuffs = PuppeteerSettings.TrackedDebuffs
local function debuffSorter(a, b)
    return trackedDebuffs[a.name] < trackedDebuffs[b.name]
end
local enemyDebuffSorter = function(a, b)
    if a.time and not b.time then
        return true
    end
    if not a.time and b.time then
        return false
    end
    if not a.time and not b.time then
        return a.name > b.name
    end
    if a.time.own ~= b.time.own then
        return a.time.own
    end
    return a.time.endTime < b.time.endTime
end
-- Redraws the auras if they aren't what's displayed already
function PTUnitFrame:RefreshAuras()
    if self.shownAuras == self:GetCache().AurasVersion and self.shownAurasEnemy == self:IsEnemy()
            and self.shownAurasInCombat == UnitAffectingCombat("player") then
        self.aurasDirty = false
        return
    end
    self:UpdateAuras()
end

-- Inserts the aura into the sorted array of the count, after those it doesn't come before
local function insertSorted(auras, count, aura, comesBefore)
    local i = count
    while i > 0 and comesBefore(aura, auras[i]) do
        auras[i + 1] = auras[i]
        i = i - 1
    end
    auras[i + 1] = aura
end

-- Reused by each redraw
local shownBuffs = {}
local shownDebuffs = {}
local typedDebuffs = {}

function PTUnitFrame:UpdateAuras()
    Puppeteer.StartTiming("UFUpdateAuras")
    local profile = self:GetProfile()
    local unit = self.unit
    local enemy = self:IsEnemy()
    local cache = self:GetCache()
    self.aurasDirty = false
    self.shownAuras = cache.AurasVersion
    self.shownAurasEnemy = enemy
    self.shownAurasInCombat = UnitAffectingCombat("player")

    if profile.AuraTracker.Height < 1 then
        self:ReleaseAuras(self.buffIcons, 0)
        self:ReleaseAuras(self.debuffIcons, 0)
        return
    end

    if cache.HasImportantDebuff then
        if not self.highlightBorder then
            self.highlightBorder = PTGuiLib.Get("puppeteer_highlight_border")
            self.highlightBorder:AttachToUnitFrame(self)
        end
    else
        if self.highlightBorder then
            self.highlightBorder:Dispose()
            self.highlightBorder = nil
        end
    end
    
    local combatHiddenBuffs = PuppeteerSettings.CombatHiddenBuffs
    local alwaysHiddenBuffs = PuppeteerSettings.AlwaysHiddenBuffs
    local inCombat = self.shownAurasInCombat

    local buffs, buffCount = shownBuffs, 0
    local cachedBuffs = cache.Buffs
    for i = 1, table.getn(cachedBuffs) do
        local buff = cachedBuffs[i]
        local name = buff.name
        if enemy then
            buffCount = buffCount + 1
            buffs[buffCount] = buff
        elseif trackedBuffs[name] and not (inCombat and combatHiddenBuffs[name]) and not alwaysHiddenBuffs[name] then
            insertSorted(buffs, buffCount, buff, buffSorter)
            buffCount = buffCount + 1
        end
    end

    local trackedDebuffTypes = PuppeteerSettings.TrackedDebuffTypesSet
    local debuffs, debuffCount = shownDebuffs, 0 -- Tracked by name, followed by those that are only of a tracked type
    local typedCount = 0
    local cachedDebuffs = cache.Debuffs
    for i = 1, table.getn(cachedDebuffs) do
        local debuff = cachedDebuffs[i]
        if enemy then
            if util.IsSuperWowPresent() then
                insertSorted(debuffs, debuffCount, debuff, enemyDebuffSorter)
            else
                debuffs[debuffCount + 1] = debuff
            end
            debuffCount = debuffCount + 1
        elseif trackedDebuffs[debuff.name] then
            insertSorted(debuffs, debuffCount, debuff, debuffSorter)
            debuffCount = debuffCount + 1
        elseif trackedDebuffTypes[debuff.type] then
            typedCount = typedCount + 1
            typedDebuffs[typedCount] = debuff
        end
    end
    for i = 1, typedCount do
        debuffCount = debuffCount + 1
        debuffs[debuffCount] = typedDebuffs[i]
        typedDebuffs[i] = nil
    end

    local auraTrackerProps = profile.AuraTracker
    local width = auraTrackerProps.Width == "Anchor" and auraTrackerProps:GetAnchorComponent(self):GetWidth() or auraTrackerProps.Width
    local auraSize = auraTrackerProps.Height
    local origSize = auraSize
    local spacing = profile.TrackedAurasSpacing
    local origSpacing = spacing
    local auraCount = buffCount + debuffCount

    -- If there's not enough space, shrink until all auras fit
    while ((auraSize * auraCount) + (spacing * (auraCount - 1)) > width) and auraSize >= 1 do
        auraSize = auraSize - 1
        spacing = (auraSize / origSize) * origSpacing
    end

    local yOffset = profile.TrackedAurasAlignment == "TOP" and 0 or origSize - auraSize
    self:ShowAuras(self.buffIcons, "Buff", buffs, buffCount, yOffset, auraSize, spacing)
    self:ShowAuras(self.debuffIcons, "Debuff", debuffs, debuffCount, yOffset, auraSize, spacing)
    Puppeteer.EndTiming("UFUpdateAuras")
end

function PTUnitFrame:ApplyAuraTooltip(auraFrame)
    local index = auraFrame.auraIndex
    local type = auraFrame.auraType
    local auraData = auraFrame.auraData

    local tooltip = AuraTooltip
    local cache = self:GetCache()
    tooltip:SetOwner(auraFrame, "ANCHOR_BOTTOMLEFT")
    local unit = self:GetResolvedUnit()
    if auraData then
        if type == "Buff" then
            tooltip:SetUnitBuff(unit, index)
        else
            tooltip:SetUnitDebuff(unit, index)
        end
        local auraTime = auraData.time
        if auraTime then
            local seconds = math.floor(auraTime.startTime - GetTime() + auraTime.duration)
            local time
            local format
            if seconds < 60 then
                time = seconds
                if time == 1 then
                    format = SPELL_TIME_REMAINING_SEC
                else
                    format = SPELL_TIME_REMAINING_SEC_P1
                end
            else
                time = math.ceil(seconds / 60)
                format = SPELL_TIME_REMAINING_MIN_P1
            end
            if auraTime.ownerName and seconds > -10 then
                tooltip:AddDoubleLine(string.format(format, time), "Caster: "..auraTime.ownerName)
                --if not auraTime.nampower then
                --    tooltip:AddLine("Not From Nampower")
                --end
            else
                tooltip:AddLine(string.format(format, time))
            end
        end
        tooltip:Show()
    else
        Puppeteer.print(colorize("Hovered over phantom aura!", 1, 0.3, 0.3))
        Puppeteer.print("Unit: "..self:GetUnit())
        Puppeteer.print("Aura: "..index.." ("..type..")")
        local lastIndex = 0
        for i = 1, 33 do
            local aura = (type == "Buff" and cache.Buffs or cache.Debuffs)[i]
            if not aura then
                lastIndex = i - 1
                break
            end
        end
        Puppeteer.print("Final index: "..lastIndex)
    end
end

local debuffTypeBorderColors = {
    ["Magic"] = {0.2, 0.6, 1.0},
    ["Curse"] = {0.6, 0.0, 1.0},
    ["Disease"] = {0.6, 0.4, 0},
    ["Poison"] = {0.0, 0.6, 0},
    ["Other"] = {1, 0, 0}
}
local selfBorderedBuffs = util.ToSet({
    "Renew",
    "Greater Heal",
    "Rejuvenation",
    "Regrowth",
    "Blessing of Sacrifice", "Hand of Sacrifice"
})
-- Makes the icons of the type display the auras, changing only what's different. Empties the array of auras.
function PTUnitFrame:ShowAuras(icons, type, auras, count, yOffset, size, spacing)
    for i = 1, count do
        local component = icons[i]
        if not component then
            component = self:GetUnusedAura(type)
            icons[i] = component
        end
        local offset = (i - 1) * (size + spacing)
        if component.shownOffset ~= offset or component.shownYOffset ~= yOffset then
            component.shownOffset = offset
            component.shownYOffset = yOffset
            if type == "Buff" then
                component.frame:SetPoint("TOPLEFT", offset, -yOffset)
            else
                component.frame:SetPoint("TOPRIGHT", -offset, -yOffset)
            end
        end
        self:SetAura(component, auras[i], type, size)
        auras[i] = nil
    end
    if table.getn(icons) > count then
        self:ReleaseAuras(icons, count)
    else
        table.setn(icons, count)
    end
end

function PTUnitFrame:SetAura(component, aura, type, size)
    local stacks = aura.stacks
    local name = aura.name
    local time = aura.time
    local enemy = self.shownAurasEnemy
    local frame = component.frame
    frame.auraData = aura
    frame.auraIndex = aura.index
    if component.shownSize ~= size then
        component.shownSize = size
        frame:SetWidth(size)
        frame:SetHeight(size)
        setAuraStacks(component, component.shownStacks or 1, size)
        setDurationSize(component, size)
    end
    if component.shownName == name and component.shownSerial == aura.timeSerial and component.shownStacks == stacks
            and component.shownTexture == aura.texture and component.shownType == aura.type
            and component.shownEnemy == enemy then
        return
    end
    component.shownName = name
    component.shownSerial = aura.timeSerial
    component.shownStacks = stacks
    component.shownType = aura.type
    component.shownEnemy = enemy

    if component.shownTexture ~= aura.texture then
        component.shownTexture = aura.texture
        component.icon:SetTexture(aura.texture)
    end
    setAuraStacks(component, stacks, size)

    local ownTime = time and time.own
    if type == "Buff" then
        if ownTime and selfBorderedBuffs[name] then
            setAuraBorder(component, 1, 1, 0)
        else
            setAuraBorder(component)
        end
    elseif ownTime and enemy then
        setAuraBorder(component, 1, 1, 0)
    else
        local color = debuffTypeBorderColors[aura.type] or debuffTypeBorderColors["Other"]
        setAuraBorder(component, color[1], color[2], color[3])
    end

    if time and time.endTime - GetTime() > -4 then -- Don't display duration if the predicted time has lapsed
        startAuraTimer(component, time, size)
    else
        stopAuraTimer(component)
    end

    if AuraTooltip:IsVisible() and AuraTooltip:IsOwned(frame) then -- The icon under the cursor became another aura's
        self:ApplyAuraTooltip(frame)
    end
end

function PTUnitFrame:Initialize()
    local unit = self.unit

    local profile = self:GetProfile()

    -- Container Elements

    local rootContainer = CreateFrame("Frame", "PTUnitFrame_"..unit, UIParent)
    self.rootContainer = rootContainer
    rootContainer:SetPoint("CENTER", 0, 0)

    local container = CreateFrame("Frame", "$parentContainer", rootContainer)
    self.container = container
    container:SetAllPoints(rootContainer)

    local overlayContainer = CreateFrame("Frame", "$parentOverlayContainer", rootContainer)
    self.overlayContainer = overlayContainer
    overlayContainer:SetFrameLevel(container:GetFrameLevel() + 5)
    overlayContainer:SetAllPoints(rootContainer)

    -- Distance Text

    local distanceText = overlayContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    self.distanceText = distanceText
    distanceText:SetAlpha(profile.RangeText:GetAlpha())

    local losFrame = CreateFrame("Frame", nil, container)
    losFrame:SetFrameLevel(container:GetFrameLevel() + 3)
    local losIcon = losFrame:CreateTexture(nil, "OVERLAY")
    self.lineOfSightIcon = {frame = losFrame, icon = losIcon}
    losIcon:SetTexture("Interface\\Icons\\Spell_nature_sleep")
    losIcon:SetAlpha(profile.LineOfSightIcon:GetAlpha())
    losFrame:Hide()

    -- Role Icon

    local roleFrame = CreateFrame("Frame", nil, container)
    roleFrame:SetFrameLevel(container:GetFrameLevel() + 3)
    local roleIcon = roleFrame:CreateTexture(nil, "OVERLAY")
    self.roleIcon = {frame = roleFrame, icon = roleIcon}
    roleIcon:SetAlpha(profile.RoleIcon:GetAlpha())
    roleFrame:Hide()

    -- Raid Mark Icon

    local raidMarkFrame = CreateFrame("Frame", nil, container)
    raidMarkFrame:SetFrameLevel(container:GetFrameLevel() + 3)
    local raidMarkIcon = raidMarkFrame:CreateTexture(nil, "OVERLAY")
    self.raidMarkIcon = {frame = raidMarkFrame, icon = raidMarkIcon}
    raidMarkIcon:SetAlpha(profile.RaidMarkIcon:GetAlpha())
    raidMarkIcon:SetTexture("Interface\\TARGETINGFRAME\\UI-RaidTargetingIcons")
    raidMarkFrame:Hide()

    -- PVP Icon

    local pvpFrame = CreateFrame("Frame", nil, container)
    pvpFrame:SetFrameLevel(container:GetFrameLevel() + 4)
    local pvpIcon = pvpFrame:CreateTexture(nil, "OVERLAY")
    self.pvpIcon = {frame = pvpFrame, icon = pvpIcon}
    pvpIcon:SetAlpha(profile.PVPIcon:GetAlpha())
    pvpIcon:SetTexture("Interface\\TargetingFrame\\UI-PVP-Alliance")
    pvpIcon:SetTexCoord(3 / 64, 39 / 64, 2 / 64, 38 / 64)
    pvpFrame:Hide()

    -- Health Bar Element

    local healthBar = CreateFrame("StatusBar", "$parentHealthBar", container)
    self.healthBar = healthBar
    healthBar:SetStatusBarTexture(PT.BarStyles[profile.HealthBarStyle])
    healthBar:SetMinMaxValues(0, 1)

    local incomingHealthBar = CreateFrame("StatusBar", "$parentIncomingHealthBar", container)
    self.incomingHealthBar = incomingHealthBar
    incomingHealthBar:SetStatusBarTexture(PT.BarStyles[profile.HealthBarStyle])
    incomingHealthBar:SetMinMaxValues(0, 1)
    incomingHealthBar:SetFrameLevel(healthBar:GetFrameLevel() - 1)
    incomingHealthBar:SetStatusBarColor(0, 0.8, 0)

    local incomingDirectHealthBar = CreateFrame("StatusBar", "$parentIncomingDirectHealthBar", container)
    self.incomingDirectHealthBar = incomingDirectHealthBar
    incomingDirectHealthBar:SetStatusBarTexture(PT.BarStyles[profile.HealthBarStyle])
    incomingDirectHealthBar:SetMinMaxValues(0, 1)
    incomingDirectHealthBar:SetFrameLevel(healthBar:GetFrameLevel() - 1)
    incomingDirectHealthBar:SetStatusBarColor(0, 0.8, 0)

    -- Name Element

    local name = healthBar:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.nameText = name
    name:SetAlpha(profile.NameText:GetAlpha())

    local bg = container:CreateTexture(nil, "BACKGROUND")
    healthBar.background = bg
    bg:SetAllPoints(healthBar)
    bg:SetTexture(0.5, 0.5, 0.5, 0.25)

    -- Incoming Text
    local incomingHealText = overlayContainer:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.incomingHealText = incomingHealText

    -- Missing Health Text

    local missingHealthText = healthBar:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.missingHealthText = missingHealthText
    missingHealthText:SetAlpha(profile.HealthTexts.Missing:GetAlpha())

    -- Power Bar Element

    local powerBar = CreateFrame("StatusBar", "$parentPowerStatusBar", container)
    self.powerBar = powerBar
    powerBar:SetStatusBarTexture(PT.BarStyles[profile.PowerBarStyle])
    powerBar:SetMinMaxValues(0, 1)
    powerBar:SetValue(1)
    powerBar:SetStatusBarColor(0, 0, 1)
    powerBar:SetBackdrop({bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background"})
    local powerText = powerBar:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.powerText = powerText
    powerText:SetAlpha(profile.PowerText:GetAlpha())

    -- Button Element

    local button = CreateFrame("Button", "$parentButton", healthBar, "UIPanelButtonTemplate")
    self.button = button
    local healthText = button:GetFontString()
    self.healthText = healthText
    healthText:ClearAllPoints()


    healthText = healthBar:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.healthText = healthText

    self:RegisterClicks()
    button:SetScript("OnClick", function()
        local buttonType = arg1
        PT.UnitFrame_OnClick(buttonType, unit, self)
    end)
    button:SetScript("OnMouseDown", function()
        local buttonType = arg1
        PT.CurrentlyHeldButton = buttonType
        PT.ReapplySpellsTooltip()
        self.pressed = true
        self:AdjustHealthPosition()
    end)
    button:SetScript("OnMouseUp", function()
        PT.CurrentlyHeldButton = nil
        PT.ReapplySpellsTooltip()
        self.pressed = false
        self:AdjustHealthPosition()
    end)
    button:SetScript("OnEnter", function()
        local attachTooltipTo
        if PTOptions.SpellsTooltip.AttachTo == "Frame" then
            attachTooltipTo = self.rootContainer
        elseif PTOptions.SpellsTooltip.AttachTo == "Group" then
            attachTooltipTo = self.owningGroup:GetContainer()
        elseif PTOptions.SpellsTooltip.AttachTo == "Screen" then
            attachTooltipTo = UIParent
        else
            attachTooltipTo = self.button
        end
        PT.ApplySpellsTooltip(attachTooltipTo, unit, self.button)
        self.hovered = true
        self:UpdateHealth()
        if PTOptions.SetMouseover and util.IsSuperWowPresent() then
            SetMouseoverUnit(self:GetResolvedUnit())
        end
        PT.Mouseover = self:GetUnit()
        PT.MouseoverFrame = self
        PT.ApplyOverrideBindings()
    end)
    button:SetScript("OnLeave", function()
        PT.HideSpellsTooltip()
        self.hovered = false
        self:UpdateHealth()
        if PTOptions.SetMouseover and util.IsSuperWowPresent() then
            SetMouseoverUnit(nil)
        end
        PT.Mouseover = nil
        PT.MouseoverFrame = nil
        if PT.CurrentlyHeldButton and not util.GetAllButtonsSet()[PT.CurrentlyHeldButton] then
            self.pressed = false
            self:AdjustHealthPosition()
            PT.CurrentlyHeldButton = nil
            PT.ReapplySpellsTooltip()
        end
        PT.RemoveOverrideBindings()
    end)
    button:EnableMouse(true)

    button:SetNormalTexture(nil)
    button:SetHighlightTexture(nil)
    button:SetPushedTexture(nil)

    -- Buff Panel Element

    local buffPanel = CreateFrame("Frame", "$parentBuffPanel", container)
    self.auraPanel = buffPanel
    buffPanel:SetFrameLevel(container:GetFrameLevel() + 2)

    local targetOutline = CreateFrame("Frame", "$parentTargetOutline", rootContainer)
    self.targetOutline = targetOutline
    targetOutline:SetBackdrop({edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = profile.TargetOutline.Thickness})
    targetOutline:SetFrameLevel(container:GetFrameLevel() + 10)
    targetOutline:Hide()

    local flashFrame = CreateFrame("Frame", "$parentFlash", container)
    flashFrame:SetFrameLevel(container:GetFrameLevel() + 9)
    flashFrame.unitFrame = self
    local flashTexture = flashFrame:CreateTexture(nil, "OVERLAY")
    self.flashTexture = {frame = flashFrame, texture = flashTexture}
    flashTexture:SetTexture(1, 1, 1)
    flashFrame:Hide()

    self.showsIncoming = nil
    self.shownBackground = nil
    self:SetHealthBarValue(0)
    self:SizeElements()
end

function PTUnitFrame:SizeElements()
    self.positionedHealthProps = nil
    local profile = self:GetProfile()
    local width = profile.Width
    local healthBarHeight = profile.HealthBarHeight
    local powerBarHeight = profile.PowerBarHeight

    local rootContainer = self.rootContainer
    rootContainer:SetWidth(width)

    local overlayContainer = self.overlayContainer
    overlayContainer:SetWidth(width)

    local container = self.container
    container:SetWidth(width)

    local healthBar = self.healthBar
    healthBar:SetWidth(width)
    healthBar:SetHeight(healthBarHeight)
    healthBar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -profile.PaddingTop)

    local incomingHealthBar = self.incomingHealthBar
    incomingHealthBar:SetWidth(width)
    incomingHealthBar:SetHeight(healthBarHeight)
    incomingHealthBar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -profile.PaddingTop)

    local directIncomingHealthBar = self.incomingDirectHealthBar
    directIncomingHealthBar:SetWidth(width)
    directIncomingHealthBar:SetHeight(healthBarHeight)
    directIncomingHealthBar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -profile.PaddingTop)

    local powerBar = self.powerBar
    powerBar:SetWidth(width)
    powerBar:SetHeight(powerBarHeight)
    powerBar:SetPoint("TOPLEFT", healthBar, "BOTTOMLEFT", 0, 0)

    local button = self.button
    button:SetWidth(healthBar:GetWidth())
    button:SetHeight(healthBar:GetHeight() + powerBar:GetHeight())
    button:SetPoint("TOP", 0, 0)

    local name = self.nameText
    self:UpdateComponent(name, profile.NameText)

    self:AdjustHealthPosition()

    local powerText = self.powerText
    self:UpdateComponent(powerText, profile.PowerText)

    local incomingHealText = self.incomingHealText
    self:UpdateComponent(incomingHealText, profile.IncomingHealText)

    local distanceText = self.distanceText
    self:UpdateComponent(distanceText, profile.RangeText)

    local losFrame = self.lineOfSightIcon.frame
    self:UpdateComponent(self.lineOfSightIcon.frame, profile.LineOfSightIcon)

    local losIcon = self.lineOfSightIcon.icon
    losIcon:SetAllPoints(losFrame)

    local roleFrame = self.roleIcon.frame
    self:UpdateComponent(roleFrame, profile.RoleIcon)

    local roleIcon = self.roleIcon.icon
    roleIcon:SetAllPoints(roleFrame)

    local raidMarkFrame = self.raidMarkIcon.frame
    self:UpdateComponent(raidMarkFrame, profile.RaidMarkIcon)

    local raidMarkIcon = self.raidMarkIcon.icon
    raidMarkIcon:SetAllPoints(raidMarkFrame)

    local pvpFrame = self.pvpIcon.frame
    self:UpdateComponent(pvpFrame, profile.PVPIcon)

    local pvpIcon = self.pvpIcon.icon
    pvpIcon:SetAllPoints(pvpFrame)

    local auraPanel = self.auraPanel
    self:UpdateComponent(auraPanel, profile.AuraTracker)

    self:UpdateComponent(self.targetOutline, profile.TargetOutline)

    self:UpdateComponent(self.flashTexture.frame, profile.Flash)
    self.flashTexture.texture:SetAllPoints(self.flashTexture.frame)

    rootContainer:SetHeight(self:GetHeight())
    overlayContainer:SetHeight(self:GetHeight())
    container:SetHeight(self:GetHeight())
end

function PTUnitFrame:AdjustHealthPosition(showMissing)
    local profile = self:GetProfile()
    if showMissing == nil then
        showMissing = self:ShouldShowMissingHealth()
    end

    local healthTexts = profile.HealthTexts
    local healthTextProps = (showMissing and not profile.MissingHealthInline) and 
        healthTexts.WithMissing or healthTexts.Normal
    local missingHealthTextProps = healthTexts.Missing

    if self.positionedHealthProps == healthTextProps and self.positionedPressed == self.pressed then
        return
    end
    self.positionedHealthProps = healthTextProps
    self.positionedPressed = self.pressed

    local xOffset, yOffset
    if self.pressed then
        xOffset, yOffset = 1, -1
    end
    self:UpdateComponent(self.healthText, healthTextProps, xOffset, yOffset)
    self:UpdateComponent(self.missingHealthText, missingHealthTextProps, xOffset, yOffset)
end

local alignmentAnchorMap = {
    ["LEFT"] = {
        ["TOP"] = "TOPLEFT",
        ["CENTER"] = "LEFT",
        ["BOTTOM"] = "BOTTOMLEFT",
    },
    ["CENTER"] = {
        ["TOP"] = "TOP",
        ["CENTER"] = "CENTER",
        ["BOTTOM"] = "BOTTOM",
    },
    ["RIGHT"] = {
        ["TOP"] = "TOPRIGHT",
        ["CENTER"] = "RIGHT",
        ["BOTTOM"] = "BOTTOMRIGHT",
    }
}
function PTUnitFrame:UpdateComponent(component, props, xOffset, yOffset)
    xOffset = xOffset or 0
    yOffset = yOffset or 0

    local anchor = props:GetAnchorComponent(self)

    component:ClearAllPoints()
    if component.SetFont then -- Must be a FontString
        component:SetWidth(math.min(props:GetMaxWidth(), anchor:GetWidth()))
        component:SetHeight(props.FontSize * 1.25)
        component:SetFont("Fonts\\FRIZQT__.TTF", props.FontSize, props.Outline and "OUTLINE" or nil)
        if props.Outline then
            component:SetShadowOffset(0, 0)
        end
        component:SetJustifyH(props.AlignmentH)
        component:SetJustifyV(props.AlignmentV)
    else
        component:SetWidth(props:GetWidth(self))
        component:SetHeight(props:GetHeight(self))
    end
    local alignment = alignmentAnchorMap[props.AlignmentH][props.AlignmentV]
    component:SetPoint(alignment, anchor, alignment, props:GetOffsetX() + xOffset, props:GetOffsetY() + yOffset)
end

function PTUnitFrame:GetCache()
    return PTUnit.Get(self.unit)
end

function PTUnitFrame:GetAfflictedDebuffTypes()
    return self:GetCache().AfflictedDebuffTypes
end

function PTUnitFrame:GetTrackedDebuffTypes()
    return self:GetCache().TrackedDebuffTypes
end

function PTUnitFrame:GetWidth()
    return self:GetProfile().Width
end

function PTUnitFrame:GetHeight()
    return self:GetProfile():GetHeight()
end

function PTUnitFrame:GetName()
    if self:IsFake() then
        return self.fakeStats.name
    end
    return UnitName(self.unit)
end

function PTUnitFrame:GetClass()
    if self:IsFake() then
        return self.fakeStats.class
    end
    return util.GetClass(self.unit)
end

function PTUnitFrame:IsPlayer()
    return UnitIsPlayer(self.unit)
end

function PTUnitFrame:IsEnemy()
    return UnitCanAttack("player", self.unit)
end

function PTUnitFrame:IsFake()
    return Puppeteer.TestUI and not UnitExists(self.unit)
end

function PTUnitFrame:GetRole()
    return Puppeteer.GetUnitAssignedRole(self:GetUnit())
end

function PTUnitFrame:HasAggro()
    local unit = self:GetUnit()
    if self.isCustomUnit then
        if not self.guidUnit then
            return false
        end
        unit = PTUnitProxy.ResolveCustomUnit(self.guidUnit)
        if not unit then
            return false
        end
    end
    return Puppeteer.Banzai:GetUnitAggroByUnitId(unit)
end

local roleTexturesPath = PTUtil.GetAssetsPath().."textures\\roles\\"
local roleTextures = {
    ["Tank"] = roleTexturesPath.."Tank",
    ["Healer"] = roleTexturesPath.."Healer",
    ["Damage"] = roleTexturesPath.."Damage"
}
function PTUnitFrame:UpdateRole()
    local role = self:GetRole()
    self.roleIcon.icon:SetTexture(roleTextures[role])
    if role then
        self.roleIcon.frame:Show()
    else
        self.roleIcon.frame:Hide()
    end
end

function PTUnitFrame:GetProfile()
    return self.owningGroup:GetProfile()
end


-- Out of Range Arrow
local deadArrowDistance = 30
local arrow = PTGuiLib.Get("puppeteer_arrow")
arrow:SetGradientColors({{1, 0, 0}, {1, 1, 0}, {0, 1, 0}})
arrow:SetSize(28, 21)
arrow:Hide()
local function PTArrowUpdater_OnUpdate()
    local unit = Puppeteer.Mouseover
    if not UnitExists(unit) then
        arrow:Hide()
        return
    end
    local enemy = UnitCanAttack(unit, "player")
    local unitFrame = Puppeteer.MouseoverFrame
    local outOfRange = PTUnit.Get(unit):GetDistance() > 
        (enemy and -1 or (UnitIsDead(unit) and deadArrowDistance or (unitFrame:GetOutOfRangeThreshold() - 1)))
    if outOfRange and util.GetUnitPosition(unitFrame:GetResolvedUnit()) then
        local overlay = unitFrame.overlayContainer
        if arrow:GetParent() ~= overlay then
            arrow:SetParent(overlay)
            arrow:SetPoint("CENTER", unitFrame.button, "CENTER")
            arrow:SetFrameLevel(overlay:GetFrameLevel() + 50)
        end

        if enemy then
            local facingAngle = util.GetFacingAngle(unit)
            if not facingAngle then
                arrow:Hide()
                return
            end
            if not (PTUnit.Get(unit):GetDistance() > unitFrame:GetOutOfRangeThreshold() - 1) and 
                    (facingAngle < (math.pi * 0.5) or facingAngle > (math.pi * 1.5)) then
                arrow:Hide()
                return
            end
        end
        local cameraAngle = util.GetCameraFacingAngle(unit)
        if not cameraAngle then
            arrow:Hide()
            return
        end
        arrow:Show()
        arrow:SetDirection(cameraAngle)
    else
        arrow:Hide()
    end
end
local updater = CreateFrame("Frame", "PTArrowUpdater")

function Puppeteer.SetOutOfRangeArrowEnabled(enabled)
    updater:SetScript("OnUpdate", (enabled and util.EnabledModFeatures["Friendly Position"]) and PTArrowUpdater_OnUpdate or nil)
    arrow:Hide()
end