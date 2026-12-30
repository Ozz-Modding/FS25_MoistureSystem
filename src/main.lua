MoistureSystem = {}

MoistureSystem.dir = g_currentModDirectory
MoistureSystem.SaveKey = "MoistureSystem"

MoistureSystem.MapProfileDefaults = {
    FS25_Witcombe                        = "ukwest",
    FS25_calmsden                        = "ukwest",
    FS25_Saxlingham                      = "ukeast",
    FS25_Saxlingham_crossplay            = "ukeast",
    FS25_Mindenerwald                    = "centraleurope",
    FS25_Helden                          = "centraleurope",
    FS25_Birgland                        = "centraleurope",
    FS25_Geistal                         = "centraleurope",
    FS25_Klattenhof                      = "centraleurope",
    FS25_SchwesingBahnhof                = "centraleurope",
    FS25_Schellenberg                    = "centraleurope",
    FS25_Oberschwaben_crossplay          = "centraleurope",
    FS25_Pfaffenwinkel                   = "centraleurope",
    FS25_DH_crossplay                    = "centraleurope",
    FS25_Lunow_crossplay                 = "centraleurope",
    FS25_Daheim                          = "centraleurope",
    FS25_The_Mechet                      = "centraleurope",
    FS25_Pallegney                       = "centraleurope",
    FS25_The_Pichonniere_Valley          = "centraleurope",
    FS25_DeFrieseWouden                  = "centraleurope",
    FS25_Solek                           = "centraleurope",
    FS25_Cybuchowo                       = "centraleurope",
    FS25_WolaZabierzowska                = "centraleurope",
    FS25_Szpakowo                        = "centraleurope",
    FS25_Szpakowo_pc                     = "centraleurope",
    FS25_CarpathianCountryside_crossplay = "centraleurope",
    FS25_Fenyerpuszta                    = "centraleurope",
    FS25_Ujret                           = "centraleurope",
    FS25_Monteriggioni                   = "mediterranean",
    FS25_Iowa_Plains_View                = "usmidwest",
    FS25_Alma_Missouri                   = "usmidwest",
    FS25_fourFields                      = "usmidwest",
    FS25_silverrunForest                 = "uspnw",
    FS25_AgroForests                     = "uspnw",
    FS25_Smoky_Mountain_Farming          = "usmidwest",
    FS25_Estancia_Sao_Carlos             = "brazilcentral",
    FS25_New_Gloria_Farm                 = "brazilcentral",
    FS25_Sumidouro_Farm                  = "brazilcentral",
    FS25_Rancho_Fundo                    = "brazilcentral",
    FS25_Chapadao_Farm                   = "brazilcentral",
    FS25_Pirambeiras                     = "brazilcentral",
    FS25_BR163_Brazil                    = "brazilcentral",
    FS25_3_Marias_Farm                   = "brazilcentral",
    FS25_Estancia_Lapacho                = "brazilcentral",
    FS25_Gaucho_Fields                   = "brazilsouth",
    FS25_Pertile                         = "brazilsouth",
    FS25_Turvo_Map                       = "brazilsouth",
}

-- Global rate scalar for field moisture movement (gain and loss alike).
-- 1.0 = original tuning; raise to make moisture chase the clamp bounds faster.
MoistureSystem.RATE_SCALE = 1.1

-- Field moisture rates, in percentage points per game hour on 1-day months (longer months scale
-- through getScaleFactor). These are the only things that move field moisture: what the player sees
-- in the sky decides which apply, and the monthly min/max is just a backstop. If moisture comes out
-- wrong, tune these.
MoistureSystem.FIELD_RAIN_GAIN = 3.6          -- full-intensity rain on bone-dry ground
MoistureSystem.FIELD_SATURATION = 36          -- moisture % at which rain runs off instead of soaking in
MoistureSystem.FIELD_DRY_LOSS = 1.7           -- clear sky, sun overhead, 20 degrees C, 15% moisture
MoistureSystem.FIELD_DRY_TEMP_POWER = 3.2     -- how strongly warmth speeds drying
MoistureSystem.FIELD_DRY_MOISTURE_POWER = 3.8 -- wet ground dries much faster than dry ground (must not be 1)
MoistureSystem.FIELD_DRY_SUN_POWER = 5        -- how much a low autumn/winter sun weakens drying
MoistureSystem.FIELD_DRY_CLOUD_FACTOR = 0.8   -- drying under cloud, relative to clear sky
MoistureSystem.FIELD_DRY_NIGHT_FACTOR = 0.05  -- drying after sunset, relative to an overhead sun
-- Drought: once it has not rained for this many months, drying speeds up steadily the longer it lasts.
-- Any shower resets it. Without this, drying fades out as the ground dries and crops never wither.
MoistureSystem.FIELD_DROUGHT_START_MONTHS = 0.85
MoistureSystem.FIELD_DROUGHT_GAIN = 12        -- extra drying speed per further month (12 = +1200%)

function MoistureSystem:getScaleFactor()
    local daysPerPeriod = g_currentMission.environment.daysPerPeriod or 1
    local clamped = math.min(daysPerPeriod, 5)
    return 1 / (clamped ^ 0.7)
end

function MoistureSystem:getDefaultProfileForMap()
    local env = g_currentMission and g_currentMission.missionInfo and g_currentMission.missionInfo.customEnvironment
    if env then
        local mapped = MoistureSystem.MapProfileDefaults[env]
        if mapped then return mapped end
    end
    return "ukwest"
end

function MoistureSystem:loadMap()
    g_currentMission.MoistureSystem = self
    self.didLoadFromXML = false
    -- Seeded flat here, filled in for real by setHeights() at onStartMission. On an MP
    -- client the player spawns and the HUD starts calling getMoistureAtPosition long
    -- before the mission actually starts, so these must never be nil (issue #85).
    self.minHeight = 0
    self.maxHeight = 0
    self.midHeight = 0
    self.currentMoisturePercent = 0
    self.timeSinceLastUpdate = 0
    self.updateInterval = 500
    self.syncInterval = 2000
    self.timeSinceLastSync = 0
    self.moistureDirty = false
    self.missionStarted = false

    self.settings = {
        weatherProfile = MoistureSystem:getDefaultProfileForMap(),
        moistureLossMultiplier = 3.0,
        moistureGainMultiplier = 3.0,
        teddingMoistureReduction = 0.04,
        hayConversionThreshold = 0.08,
        witheringEnabled = true,
        baleRotEnabled = true,
        baleRotRate = 1.0,
        baleExposureDecayRate = 1.0,
        qualityDecayMultiplier = 1.0,
        dryingSpeed = 0.01,
        sellDryingChargeRate = 1.0,
        showFieldMoisture = false,
        moistureMeterReporting = MoistureSettings.METER_REPORTING_BLINKING,
        overrideWeather = true,
        irrigationCostMultiplier = 1.0,
        irrigationContractors = 1,
        irrigationContractorCapacity = 8
    }

    g_currentMission.groundPropertyTracker = GroundPropertyTracker.new()

    g_currentMission.baleRottingSystem = BaleRottingSystem.new()

    g_currentMission.dryingSystem = DryingSystem.new()

    g_currentMission.witheringSystem = WitheringSystem.new()

    g_currentMission.irrigationSystem = IrrigationSystem.new()

    -- Drive the ground tracker and bale rotting system off their own engine
    -- update(dt) hooks rather than hand-pumping them from MoistureSystem:update.
    -- They unregister themselves in deleteMap (fresh instances are built per
    -- mission load, so a stale listener would otherwise double-update).
    addModEventListener(g_currentMission.groundPropertyTracker)
    addModEventListener(g_currentMission.baleRottingSystem)

    self.objectInfo = {}
    self.objectMoistureTimestamps = {}
    self.pendingObjectRequests = {}

    self.QUALITY_DECAY_RATE = 0.167

    -- Initialize LRU cache for getMoistureAtPosition
    self.moistureCache = {}
    self.moistureCacheOrder = {}
    self.moistureCacheMaxSize = 10

    self:loadFromXMLFile()

    if g_gui then
        MoistureSettings.addSettingsToMenu()
    end

    self:loadGUI()

    if g_addCheatCommands and g_currentMission:getIsServer() then
        addConsoleCommand("msSetMoisture", "Set Moisture", "consoleCommandSetMoisture", self)
        addConsoleCommand("msMoistureLog", "Toggle hourly moisture logging to log.txt", "consoleCommandMoistureLog", self)
        local wps = g_currentMission.WeatherProfileSystem
        addConsoleCommand("msWeatherDebug", "Dump active weather profile/scenario", "consoleCommandWeatherDebug", wps)
        addConsoleCommand("msSetScenario", "Force-set active weather scenario", "consoleCommandSetScenario", wps)
        addConsoleCommand("msListScenarios", "List scenarios for active profile", "consoleCommandListScenarios", wps)
        addConsoleCommand("msSweepDebug", "Report ground drying-sweep throughput", "consoleCommandSweepDebug",
            g_currentMission.groundPropertyTracker)
        g_currentMission.irrigationSystem:registerConsoleCommands()
    end

    -- Selling a farmland deletes its boost and its job. Subscribed here rather
    -- than in onStartMission because ownership is also restored during load;
    -- IrrigationSystem guards both cases (see its onFarmlandOwnerChanged).
    if g_currentMission:getIsServer() then
        g_messageCenter:subscribe(MessageType.FARMLAND_OWNER_CHANGED,
            IrrigationSystem.onFarmlandOwnerChanged, g_currentMission.irrigationSystem)
    end
end

function MoistureSystem:consoleCommandSetMoisture(newMoisture)
    if not g_currentMission:getIsServer() then return end
    local newMoistureNum = tonumber(newMoisture)
    if newMoisture == nil or newMoistureNum == nil then
        return "Usage: msSetMoisture value[1-100]"
    end
    newMoistureNum = math.max(1, math.min(100, newMoistureNum)) / 100
    self.currentMoisturePercent = newMoistureNum
    self:invalidateMoistureCache()
    self.moistureDirty = true
    return string.format("New moisture is %.3f", newMoistureNum)
end

---
-- Toggle the hourly balance log. Off by default and never saved, so it only runs when asked for.
---
function MoistureSystem:consoleCommandMoistureLog()
    if not g_currentMission:getIsServer() then return end
    self.moistureLogEnabled = not self.moistureLogEnabled
    if not self.moistureLogEnabled then return "Moisture log OFF" end

    print(string.format("MSLOG_START,profile=%s,weatherControl=%s,gain=%.2f,loss=%.2f,daysPerPeriod=%d",
        self.settings.weatherProfile, tostring(self.settings.overrideWeather),
        self.settings.moistureGainMultiplier, self.settings.moistureLossMultiplier,
        g_currentMission.environment.daysPerPeriod))
    print("MSLOG_COLUMNS,year,month,day,hour,scenario,weather,rain,snow,hail,temp,moisture," ..
        "fieldMin,fieldAvg,fieldMax,clampMin,clampMax,timeScale")
    self:logMoistureSample()
    return "Moisture log ON - one MSLOG line per game hour in log.txt"
end

---
-- Print one CSV line of current weather and moisture. Field figures are sampled at field centres
-- through getMoistureAtPosition, so they include the terrain and irrigation adjustments a harvest sees.
---
function MoistureSystem:logMoistureSample()
    local environment = g_currentMission.environment
    local weather = environment.weather
    local wps = g_currentMission.WeatherProfileSystem
    local month = MoistureSystem.periodToMonth(environment.currentPeriod)
    local clamp = wps:getClampForMonth(month)

    local fieldMin, fieldMax, sum, count = math.huge, -math.huge, 0, 0
    for _, field in pairs(g_fieldManager.fields) do
        local x, z = field:getCenterOfFieldWorldPosition()
        if x ~= nil and z ~= nil then
            local moisture = self:getMoistureAtPosition(x, z)
            fieldMin = math.min(fieldMin, moisture)
            fieldMax = math.max(fieldMax, moisture)
            sum = sum + moisture
            count = count + 1
        end
    end
    if count == 0 then
        fieldMin, fieldMax, sum, count = self.currentMoisturePercent, self.currentMoisturePercent,
            self.currentMoisturePercent, 1
    end

    print(string.format("MSLOG,%d,%d,%d,%d,%s,%s,%.2f,%.2f,%.2f,%.1f,%.2f,%.2f,%.2f,%.2f,%.1f,%.1f,%.0f",
        environment.currentYear, month, environment.currentMonotonicDay, environment.currentHour,
        tostring(wps.activeScenarioId), tostring(WeatherType.getName(weather:getCurrentWeatherType())),
        weather:getRainFallScale(), weather:getSnowFallScale(), weather:getHailFallScale(),
        weather.temperatureUpdater:getTemperatureAtTime(environment.dayTime),
        self.currentMoisturePercent * 100, fieldMin * 100, sum / count * 100, fieldMax * 100,
        clamp.min, clamp.max, g_currentMission:getEffectiveTimeScale()))
end

function MoistureSystem:delete()
    if g_addCheatCommands then
        removeConsoleCommand("msSetMoisture")
        removeConsoleCommand("msMoistureLog")
        removeConsoleCommand("msWeatherDebug")
        removeConsoleCommand("msSetScenario")
        removeConsoleCommand("msListScenarios")
        removeConsoleCommand("msSweepDebug")
    end
    if g_currentMission ~= nil and g_currentMission.irrigationSystem ~= nil then
        g_currentMission.irrigationSystem:delete()
    end
end



function MoistureSystem:loadGUI()
    g_gui:loadProfiles(MoistureSystem.dir .. "src/gui/guiProfiles.xml")
    local gradesFrame = MoistureGuiGrades.new(g_i18n)
    g_gui:loadGui(MoistureSystem.dir .. "src/gui/MoistureGuiGrades.xml", "MoistureGuiGrades", gradesFrame, true)

    local pricesFrame = MoistureGuiPrices.new(g_i18n)
    g_gui:loadGui(MoistureSystem.dir .. "src/gui/MoistureGuiPrices.xml", "MoistureGuiPrices", pricesFrame, true)

    local weatherFrame = MoistureGuiWeather.new(g_i18n)
    g_gui:loadGui(MoistureSystem.dir .. "src/gui/MoistureGuiWeather.xml", "MoistureGuiWeather", weatherFrame, true)

    local dryingFrame = MoistureGuiDrying.new(g_i18n)
    g_gui:loadGui(MoistureSystem.dir .. "src/gui/MoistureGuiDrying.xml", "MoistureGuiDrying", dryingFrame, true)

    local irrigationFrame = MoistureGuiIrrigation.new(g_i18n)
    g_gui:loadGui(MoistureSystem.dir .. "src/gui/MoistureGuiIrrigation.xml", "MoistureGuiIrrigation",
        irrigationFrame, true)

    self.moistureGui = MoistureGui:new(g_messageCenter, g_i18n, g_inputBinding)
    g_gui:loadGui(MoistureSystem.dir .. "src/gui/MoistureGui.xml", "MoistureGui", self.moistureGui)
end

function MoistureSystem:update(dt)
    if not g_currentMission:getIsServer() then return end

    self.timeSinceLastUpdate = self.timeSinceLastUpdate + dt

    -- Only update every updateInterval milliseconds
    -- At very high fast-forward a normal interval spans several game hours and would step right over
    -- short showers, so also update whenever half a game hour has passed.
    local gameMs = self.timeSinceLastUpdate * g_currentMission:getEffectiveTimeScale()
    if self.timeSinceLastUpdate >= self.updateInterval or gameMs >= 1800000 then
        self:updateMoistureLevel(self.timeSinceLastUpdate)
        self.timeSinceLastUpdate = 0
    end

    -- groundPropertyTracker and baleRottingSystem drive their own update(dt) via
    -- addModEventListener (registered in loadMap), so they are not pumped from
    -- here. MoistureSystem:updateMoistureLevel feeds the global field delta into
    -- the tracker's drying accumulator each cycle.

    SellingStationExtension.update()

    -- Sync to clients periodically (batched)
    self.timeSinceLastSync = self.timeSinceLastSync + dt
    if self.timeSinceLastSync >= self.syncInterval then
        self:syncToClients()
        self.timeSinceLastSync = 0
    end
end

---
-- Update moisture level based on weather conditions
-- @param timescale: Time elapsed in milliseconds since last update
---
function MoistureSystem:updateMoistureLevel(delta)
    if not g_currentMission:getIsServer() then return end
    local scaledDelta = (delta * g_currentMission:getEffectiveTimeScale()) / 10000000
    local weather = g_currentMission.environment.weather

    -- Get current weather conditions
    local rainfall = weather:getRainFallScale()
    local snowfall = weather:getSnowFallScale()
    local hailfall = weather:getHailFallScale()
    -- Floored at 0: the loss rate is proportional to temperature, so a sub-zero reading would
    -- flip its sign and make dry freezing weather add moisture.
    local temperature = math.max(0,
        weather.temperatureUpdater:getTemperatureAtTime(g_currentMission.environment.dayTime))
    local currentHour = g_currentMission.environment.currentHour

    -- Calculate moisture delta
    local moistureDelta = 0

    local scaleFactor = self:getScaleFactor()
    if rainfall > 0 or snowfall > 0 or hailfall > 0 then
        moistureDelta = (rainfall + (snowfall * 0.55) + (hailfall * 0.5)) * 0.0076526775 * scaledDelta *
            self.settings.moistureGainMultiplier * scaleFactor * MoistureSystem.RATE_SCALE
    else
        -- Lose moisture from temperature (warmer = more loss)
        -- Only lose during daytime (6am-8pm) or reduced loss at night
        local daylightStart = 6
        local daylightEnd = 20
        local sunFactor = (currentHour >= daylightStart and currentHour < daylightEnd) and 1 or 0.34

        local rateFactor = 0
        if temperature >= 45 then
            rateFactor = temperature * 0.00107008
        elseif temperature >= 35 then
            rateFactor = temperature * 0.0007847532
        elseif temperature >= 25 then
            rateFactor = temperature * 0.0003388308
        elseif temperature >= 15 then
            rateFactor = temperature * 0.000107008
        else
            rateFactor = temperature * 0.0000445588
        end

        moistureDelta = moistureDelta - (rateFactor * scaledDelta * sunFactor * self.settings.moistureLossMultiplier * scaleFactor * MoistureSystem.RATE_SCALE)
    end

    -- `moistureDelta` above now only drives cut grass, hay and swaths (fed to the tracker below).
    -- Standing fields use their own rates, which also depend on how wet the ground already is.
    self:adjustMoisture(self:getFieldMoistureDelta(
        delta * g_currentMission:getEffectiveTimeScale() / 3600000, rainfall, snowfall, hailfall, temperature))

    -- Feed the global field moisture delta and elapsed time into the tracker's
    -- drying / rain-exposure accumulators. The per-pile application is amortized
    -- across frames by the tracker's own cursor sweep (GroundPropertyTracker:update),
    -- driven from MoistureSystem:update. `delta` is raw (pre-timescale) ms; the
    -- tracker applies the timescale itself.
    if g_currentMission.groundPropertyTracker then
        g_currentMission.groundPropertyTracker:feedMoistureDelta(moistureDelta, delta)
    end
end

---
-- Field moisture change over `hours` of the weather currently in the sky. Rain, snow and hail wet the
-- ground; otherwise it dries by temperature, sun or cloud, and whether the sun is up. There is no
-- target level: a long spell without rain keeps drying until crops wither.
-- The gain/loss settings are relative to their default of 3.
---
function MoistureSystem:getFieldMoistureDelta(hours, rainfall, snowfall, hailfall, temperature)
    local environment = g_currentMission.environment
    local start = self.currentMoisturePercent * 100
    local scale = self:getScaleFactor()
    local precipitation = rainfall + snowfall * 0.55 + hailfall * 0.5

    -- Both rates depend on the current moisture, so each branch uses the exact solution over `hours`
    -- rather than one big step. Fast-forward and normal play then give the same result, and very wet
    -- ground on a hot day cannot overshoot to zero.
    if precipitation > 0 then
        local saturation = MoistureSystem.FIELD_SATURATION
        if start >= saturation then return 0 end
        local gain = MoistureSystem.FIELD_RAIN_GAIN * precipitation * scale * self.settings.moistureGainMultiplier / 3
        return (saturation - start) * (1 - math.exp(-gain * hours / saturation)) / 100
    end

    if start <= 0 then return 0 end

    local loss = MoistureSystem.FIELD_DRY_LOSS * (temperature / 20) ^ MoistureSystem.FIELD_DRY_TEMP_POWER
        * scale * self.settings.moistureLossMultiplier / 3
    if environment.isSunOn then
        -- Midday sun height for today: 1 is straight overhead, lower in autumn and winter.
        local sunHeight = math.max(0, -math.sin(environment.daylight:getSunHeightAngle()))
        loss = loss * sunHeight ^ MoistureSystem.FIELD_DRY_SUN_POWER
    else
        loss = loss * MoistureSystem.FIELD_DRY_NIGHT_FACTOR
    end
    if environment.weather:getCurrentWeatherType() ~= WeatherType.SUN then
        loss = loss * MoistureSystem.FIELD_DRY_CLOUD_FACTOR
    end
    -- timeSinceLastRain is the engine's own counter (game ms, kept in the savegame).
    local dryMonths = (environment.weather.timeSinceLastRain or 0) / (86400000 * (environment.daysPerPeriod or 1))
    loss = loss * (1 + MoistureSystem.FIELD_DROUGHT_GAIN
        * math.max(0, dryMonths - MoistureSystem.FIELD_DROUGHT_START_MONTHS))

    -- d(m)/dt = -loss * (m / 15) ^ power, with m in units of 15% moisture.
    local power = MoistureSystem.FIELD_DRY_MOISTURE_POWER
    local dried = 15 * ((start / 15) ^ (1 - power) + (power - 1) * loss * hours / 15) ^ (1 / (1 - power))
    return (dried - start) / 100
end

---
-- Adjust current moisture level while respecting min/max clamps
-- @param delta: Amount to change moisture (can be positive or negative)
---
function MoistureSystem:adjustMoisture(delta)
    if not g_currentMission:getIsServer() then return end
    local month = MoistureSystem.periodToMonth(g_currentMission.environment.currentPeriod)

    local clamp = g_currentMission.WeatherProfileSystem:getClampForMonth(month)
    local minMoisture = clamp.min / 100
    local maxMoisture = clamp.max / 100

    -- Calculate 80% of range to leave headroom for terrain-based variation
    local rangeSize = maxMoisture - minMoisture
    local innerMin = minMoisture + (rangeSize * 0.1)
    local innerMax = maxMoisture - (rangeSize * 0.1)

    -- Apply delta and clamp to 80% of range
    local newMoisture = math.max(innerMin, math.min(innerMax, self.currentMoisturePercent + delta))

    if newMoisture ~= self.currentMoisturePercent then
        self.currentMoisturePercent = newMoisture
        self:invalidateMoistureCache()
        self.moistureDirty = true
    end
end

---
-- Discard every cached position sample. This is how every writer of
-- currentMoisturePercent, and IrrigationSystem's hourly sweep, clear it.
--
-- Note the cache key rounds position to a 5m grid, so a cell straddling a
-- farmland boundary can serve a neighbouring parcel's irrigation boost within
-- 5m of the edge. That is an accepted trade-off: keying on the farmland id as
-- well would be machinery for a ten-entry cache.
---
function MoistureSystem:invalidateMoistureCache()
    self.moistureCache = {}
    self.moistureCacheOrder = {}
end

function MoistureSystem:getMoistureAtPosition(x, z)
    -- Check cache first (round to 5m grid for better hit rate)
    local cacheKey = string.format("%d_%d", math.floor(x / 5) * 5, math.floor(z / 5) * 5)
    if self.moistureCache[cacheKey] ~= nil then
        return self.moistureCache[cacheKey]
    end

    local height = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)

    local month = MoistureSystem.periodToMonth(g_currentMission.environment.currentPeriod)
    local clamp = g_currentMission.WeatherProfileSystem:getClampForMonth(month)
    local minMoisture = clamp.min / 100
    local maxMoisture = clamp.max / 100

    local moistureLevel
    -- Higher elevation = lower moisture, lower elevation = higher moisture
    local heightRange = self.maxHeight - self.minHeight
    if heightRange > 0 then
        local heightDiff = height - self.midHeight

        local headroomAbove = maxMoisture - self.currentMoisturePercent
        local headroomBelow = self.currentMoisturePercent - minMoisture
        local maxAdjustmentUp = math.min(0.02, 0.8 * headroomAbove)
        local maxAdjustmentDown = math.min(0.02, 0.8 * headroomBelow)

        local heightFactor
        if heightDiff < 0 then
            -- Below midHeight: use distance to minHeight as range
            local rangeToMin = self.midHeight - self.minHeight
            heightFactor = rangeToMin > 0 and (heightDiff / rangeToMin) or 0
            moistureLevel = self.currentMoisturePercent - (heightFactor * maxAdjustmentUp)
        else
            -- Above midHeight: use distance to maxHeight as range
            local rangeToMax = self.maxHeight - self.midHeight
            heightFactor = rangeToMax > 0 and (heightDiff / rangeToMax) or 0
            moistureLevel = self.currentMoisturePercent - (heightFactor * maxAdjustmentDown)
        end

        moistureLevel = math.max(minMoisture, math.min(maxMoisture, moistureLevel))
    else
        moistureLevel = self.currentMoisturePercent
    end

    -- Irrigation boost. Applied here, outside both height branches, so the
    -- flat-map path gets it too -- the month clamp above lives inside the
    -- heightRange branch, so applying it "after the clamp" would silently skip
    -- flat maps. Deliberately NOT clamped to the month's moistureMax: in a hot
    -- dry August that ceiling is low, and clamping would eat most of what the
    -- player bought with no way to tell before booking. The min against 1.0 is
    -- future-proofing for a raised MAX_BOOST_PP, not something that bites now.
    -- anyActiveBoosts keeps the cost at one boolean read when nobody irrigates.
    local irrigation = g_currentMission.irrigationSystem
    if irrigation ~= nil and irrigation.anyActiveBoosts then
        local farmlandId = g_farmlandManager:getFarmlandIdAtWorldPosition(x, z)
        local boost = irrigation.boosts[farmlandId]
        if boost ~= nil then
            moistureLevel = math.min(1.0, moistureLevel + boost.value)
        end
    end

    -- Store in cache with LRU eviction
    if #self.moistureCacheOrder >= self.moistureCacheMaxSize then
        local oldestKey = table.remove(self.moistureCacheOrder, 1)
        self.moistureCache[oldestKey] = nil
    end
    self.moistureCache[cacheKey] = moistureLevel
    table.insert(self.moistureCacheOrder, cacheKey)

    return moistureLevel
end

function MoistureSystem:firstLoad()
    local month = MoistureSystem.periodToMonth(g_currentMission.environment.currentPeriod)
    local clamp = g_currentMission.WeatherProfileSystem:getClampForMonth(month)
    local startMoisture = clamp.max * 0.85
    self.currentMoisturePercent = startMoisture / 100
end

function MoistureSystem:setHeights()
    local heights = {}
    for _, farmland in pairs(g_farmlandManager.farmlands) do
        if farmland.showOnFarmlandsScreen and farmland.field ~= nil then
            local field = farmland.field
            local x, z = field:getCenterOfFieldWorldPosition()
            local height = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
            table.insert(heights, height)
        end
    end

    if #heights > 0 then
        table.sort(heights)

        -- Use median for midHeight
        local midIndex = math.ceil(#heights / 2)
        self.midHeight = heights[midIndex]

        -- Use full range (min and max) so heightFactor stays within [-1, 1]
        self.minHeight = heights[1]
        self.maxHeight = heights[#heights]
    else
        self.minHeight = 0
        self.maxHeight = 0
        self.midHeight = 0
    end

    -- Anything sampled before now used the flat pre-start heights; drop it so the
    -- terrain variation applies from the first post-start lookup.
    self:invalidateMoistureCache()
end

function MoistureSystem.periodToMonth(period)
    period = period + 2
    if period > 12 then
        period = period - 12
    end
    return period
end

function MoistureSystem:getObjectInfo(uniqueId, fillType)
    if uniqueId == nil or fillType == nil then
        return nil
    end

    if not self:shouldTrackFillType(fillType) then
        return nil
    end

    local fillTypeName = g_fillTypeManager:getFillTypeNameByIndex(fillType)
    if fillTypeName == nil then
        return nil
    end

    local objectData = self.objectInfo[uniqueId]
    if objectData == nil then
        return nil
    end

    return objectData[fillTypeName]
end

function MoistureSystem:getObjectMoisture(uniqueId, fillType)
    local info = self:getObjectInfo(uniqueId, fillType)
    if info == nil then
        return nil
    end
    return info.moisture
end

function MoistureSystem:getObjectQuality(uniqueId, fillType)
    local info = self:getObjectInfo(uniqueId, fillType)
    if info == nil then
        return nil
    end
    return info.quality
end

---
-- Every Storage a silo placeable can actually draw from or fill.
--
-- A silo extension is a placeable of its own holding a bare Storage: it has no loading or
-- unloading station, no pipe and no trigger, so the only way grain reaches or leaves it is
-- through the parent silo's stations. PlaceableSiloExtension:onFinalizePlacement registers
-- its storage into every compatible station in range, but never into spec_silo.storages --
-- that list only ever holds the silo's own tanks. Reading spec_silo.storages therefore
-- misses extension grain entirely, which made a silo whose canola happened to land in an
-- extension look empty: the moisture record was pruned by hasFillType the moment it was
-- written, and the silo never appeared in the drying list (issue #87).
--
-- The stations pool all of their storages when filling and draining, so the player sees
-- silo plus extensions as one heap. We track it as one too, keyed on the parent silo.
--
-- Note an extension in range of two silos is registered with both, so its grain counts
-- toward both pools. Accepted: the error is a blend of two averages, not a lost value.
-- @return array of Storage, deduplicated
---
function MoistureSystem.getSiloStorages(placeable)
    local spec = placeable ~= nil and placeable.spec_silo or nil
    if spec == nil then
        return {}
    end

    local result = {}
    local seen = {}

    local function add(storage)
        if storage ~= nil and not seen[storage] then
            seen[storage] = true
            table.insert(result, storage)
        end
    end

    if spec.storages ~= nil then
        for _, storage in ipairs(spec.storages) do
            add(storage)
        end
    end
    if spec.unloadingStation ~= nil and spec.unloadingStation.targetStorages ~= nil then
        for _, storage in pairs(spec.unloadingStation.targetStorages) do
            add(storage)
        end
    end
    if spec.loadingStation ~= nil and spec.loadingStation.sourceStorages ~= nil then
        for _, storage in pairs(spec.loadingStation.sourceStorages) do
            add(storage)
        end
    end

    return result
end

---
-- The silo placeable whose pool a silo extension belongs to, or nil if it is not an
-- extension (or is somehow orphaned). Moisture is keyed on the parent, so anything that
-- wants to read or display an extension's grain has to resolve it first.
--
-- Cached per extension uniqueId and revalidated on every hit -- placement changes are rare
-- but selling the parent silo must not leave a stale answer behind, and the check is one
-- table lookup.
---
function MoistureSystem:getParentSiloForExtension(placeable)
    if placeable == nil or placeable.spec_siloExtension == nil then
        return nil
    end

    local storage = placeable.spec_siloExtension.storage
    if storage == nil then
        return nil
    end

    self.siloExtensionParents = self.siloExtensionParents or {}

    local function holdsStorage(silo)
        if silo == nil or silo.spec_silo == nil or silo.rootNode == nil then
            return false
        end
        local spec = silo.spec_silo
        if spec.unloadingStation ~= nil and spec.unloadingStation.targetStorages ~= nil
            and spec.unloadingStation.targetStorages[storage] ~= nil then
            return true
        end
        if spec.loadingStation ~= nil and spec.loadingStation.sourceStorages ~= nil
            and spec.loadingStation.sourceStorages[storage] ~= nil then
            return true
        end
        return false
    end

    local cached = self.siloExtensionParents[placeable.uniqueId]
    if holdsStorage(cached) then
        return cached
    end

    for _, candidate in pairs(g_currentMission.placeableSystem.placeables) do
        if holdsStorage(candidate) then
            self.siloExtensionParents[placeable.uniqueId] = candidate
            return candidate
        end
    end

    self.siloExtensionParents[placeable.uniqueId] = nil
    return nil
end

---
-- Check if an object still has any of a specific fillType
-- @param uniqueId: The uniqueId of the object
-- @param fillType: FillType index to check
-- @return true if object has this fillType with fill level > 0
---
function MoistureSystem:hasFillType(uniqueId, fillType)
    if uniqueId == nil or fillType == nil then
        return false
    end

    if not self:shouldTrackFillType(fillType) then
        return false
    end

    local object = g_currentMission:getObjectByUniqueId(uniqueId)
    if object == nil then
        return false
    end

    -- Silo plus its extensions, not just spec_silo.storages -- see getSiloStorages.
    if object.spec_silo then
        for _, storage in ipairs(MoistureSystem.getSiloStorages(object)) do
            local fillLevel = storage:getFillLevel(fillType)
            if fillLevel and fillLevel > 0 then
                return true
            end
        end
        return false
    end

    if object.spec_fillUnit == nil or object.spec_fillUnit.fillUnits == nil then
        return false
    end

    -- Check all fill units to see if any contain this fillType
    for _, fillUnit in pairs(object.spec_fillUnit.fillUnits) do
        if fillUnit.fillType == fillType and fillUnit.fillLevel > 0 then
            return true
        end
    end

    return false
end

function MoistureSystem:setObjectInfo(uniqueId, fillType, info)
    if not g_currentMission:getIsServer() then
        return
    end

    if uniqueId == nil or fillType == nil then
        return
    end

    if not self:shouldTrackFillType(fillType) then
        return
    end

    local fillTypeName = g_fillTypeManager:getFillTypeNameByIndex(fillType)
    if fillTypeName == nil then
        return
    end

    if self.objectInfo[uniqueId] == nil then
        self.objectInfo[uniqueId] = {}
    end
    self.objectInfo[uniqueId][fillTypeName] = self:hasFillType(uniqueId, fillType) and info or nil

    if self.objectInfo[uniqueId] then
        for storedFillTypeName, storedInfo in pairs(self.objectInfo[uniqueId]) do
            if storedFillTypeName ~= fillTypeName and storedInfo ~= nil then
                local storedFillType = g_fillTypeManager:getFillTypeIndexByName(storedFillTypeName)
                if storedFillType and not self:hasFillType(uniqueId, storedFillType) then
                    self.objectInfo[uniqueId][storedFillTypeName] = nil
                end
            end
        end
    end
end

function MoistureSystem:setObjectMoisture(uniqueId, fillType, moisture)
    if moisture == nil then
        self:setObjectInfo(uniqueId, fillType, nil)
        return
    end

    local existing = self:getObjectInfo(uniqueId, fillType)
    if existing then
        existing.moisture = moisture
        self:setObjectInfo(uniqueId, fillType, existing)
    else
        local quality = self:deriveQuality(fillType, moisture)
        self:setObjectInfo(uniqueId, fillType, { moisture = moisture, quality = quality })
    end
end

function MoistureSystem:initializeQualityFromMoisture()
    for _, fillTypes in pairs(self.objectInfo) do
        for fillTypeName, info in pairs(fillTypes) do
            if info.quality == nil and info.moisture then
                local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
                if fillTypeIndex then
                    info.quality = self:deriveQuality(fillTypeIndex, info.moisture)
                end
            end
        end
    end

    if g_currentMission.groundPropertyTracker then
        local allStorages = {
            g_currentMission.groundPropertyTracker.gridPiles,
            g_currentMission.groundPropertyTracker.grassPiles,
            g_currentMission.groundPropertyTracker.hayPiles,
            g_currentMission.groundPropertyTracker.strawPiles,
            g_currentMission.groundPropertyTracker.swathPiles
        }
        for _, storage in ipairs(allStorages) do
            for _, pile in pairs(storage) do
                if pile.properties.quality == nil and pile.properties.moisture then
                    pile.properties.quality = self:deriveQuality(pile.fillType, pile.properties.moisture)
                end
            end
        end
    end
end

function MoistureSystem:deriveQuality(fillType, moisture)
    if CropValueMap.Data == nil then
        return 100
    end

    local resolvedFillType = CropValueMap.Data[fillType] and fillType or nil
    if resolvedFillType == nil then
        local baseFillType = self:getBaseCropFillType(fillType)
        if baseFillType and baseFillType ~= fillType and CropValueMap.Data[baseFillType] then
            resolvedFillType = baseFillType
        end
    end

    if resolvedFillType == nil then
        return 100
    end

    local quality = CropValueMap.getQualityValue(resolvedFillType, moisture)

    -- When withering is disabled, apply severe fallback penalty below witherThreshold
    if not self.settings.witheringEnabled then
        local def = CropValueMap.getCropDef(resolvedFillType)
        if def and def.witherThreshold and moisture < def.witherThreshold then
            quality = math.min(quality, WitheringSystem.FALLBACK_QUALITY_FLOOR * 100)
        end
    end

    return math.floor(quality)
end

function MoistureSystem:getBaseCropFillType(fillType)
    self:ensureSwathFillTypes()
    return self.swathFillTypes[fillType]
end

function MoistureSystem:transferObjectInfo(sourceId, targetId, sourceLiters, targetCurrentLiters, fillType)
    if sourceId == nil or targetId == nil or sourceLiters <= 0 or fillType == nil then
        return
    end

    if not self:shouldTrackFillType(fillType) then
        return
    end

    local sourceInfo = self:getObjectInfo(sourceId, fillType)
    local targetInfo = self:getObjectInfo(targetId, fillType)

    local sourceMoisture = sourceInfo and sourceInfo.moisture or nil
    local sourceQuality = sourceInfo and sourceInfo.quality or nil

    local targetMoisture = targetInfo and targetInfo.moisture or nil
    local targetQuality = targetInfo and targetInfo.quality or nil

    if sourceMoisture == nil and targetMoisture == nil then
        -- Legacy crop with no moisture history (e.g. pre-mod save) — treat as ideal quality
        local fillTypeName = g_fillTypeManager:getFillTypeNameByIndex(fillType)
        local idealMin, idealMax = CropValueMap.getIdealRange(fillTypeName)
        if idealMin and idealMax then
            sourceMoisture = (idealMin + idealMax) / 2
        else
            sourceMoisture = 0.14
        end
        sourceQuality = 100
    elseif sourceMoisture == nil then
        return
    end

    if sourceQuality == nil then
        sourceQuality = self:deriveQuality(fillType, sourceMoisture)
    end

    if targetMoisture == nil or targetCurrentLiters <= 0 then
        self:setObjectInfo(targetId, fillType, { moisture = sourceMoisture, quality = sourceQuality })
    else
        if targetQuality == nil then
            targetQuality = self:deriveQuality(fillType, targetMoisture)
        end
        local totalLiters = targetCurrentLiters + sourceLiters
        local weightedMoisture = (targetCurrentLiters * targetMoisture) + (sourceLiters * sourceMoisture)
        local weightedQuality = (targetCurrentLiters * targetQuality) + (sourceLiters * sourceQuality)
        self:setObjectInfo(targetId, fillType, {
            moisture = weightedMoisture / totalLiters,
            quality = weightedQuality / totalLiters
        })
    end

    if not self:hasFillType(sourceId, fillType) then
        self:setObjectInfo(sourceId, fillType, nil)
    end
end

function MoistureSystem:transferObjectMoisture(sourceId, targetId, sourceLiters, targetCurrentLiters, fillType)
    self:transferObjectInfo(sourceId, targetId, sourceLiters, targetCurrentLiters, fillType)
end

---
-- Build the fillType -> classification cache from the TEDDER converter table.
-- Lazily called by the classification accessors so it works during savegame
-- load (before onStartMission).
---
function MoistureSystem:ensureFillTypeClassification()
    if self.fillTypeClass ~= nil then return end

    local class = {}
    local converter = g_fillTypeManager:getConverterDataByName("TEDDER")
    if converter ~= nil then
        for fromFillType, to in pairs(converter) do
            local targetFillType = to.targetFillTypeIndex
            if fromFillType ~= targetFillType then
                class[fromFillType] = "grass"
                class[targetFillType] = "hay"
            end
        end
    end
    self.fillTypeClass = class
end

---
-- Check if fillType is grass or grass windrow
-- @param fillType: The filltype index
-- @return true if grass type
---
function MoistureSystem:isGrassOnGroundFillType(fillType)
    self:ensureFillTypeClassification()
    return self.fillTypeClass[fillType] == "grass"
end

---
-- Check if fillType is a hay/dry grass type (converted grass)
-- @param fillType: The filltype index
-- @return true if hay/dry type
---
function MoistureSystem:isHayFillType(fillType)
    self:ensureFillTypeClassification()
    return self.fillTypeClass[fillType] == "hay"
end

---
-- Check if fillType is straw
-- @param fillType: The filltype index
-- @return true if straw type
---
function MoistureSystem:isStrawFillType(fillType)
    return fillType == FillType.STRAW
end

---
-- Check if fillType should be tracked (defined in CropValueMap or special types)
-- @param fillType: The filltype index
-- @return true if should be tracked
---
function MoistureSystem:shouldTrackFillType(fillType)
    if self:isGrassOnGroundFillType(fillType) then
        return true
    end

    if self:isStrawFillType(fillType) then
        return true
    end

    if CropValueMap.Data ~= nil and CropValueMap.Data[fillType] ~= nil then
        return true
    end

    if self:isSwathFillType(fillType) then
        return true
    end

    return false
end

function MoistureSystem:isSwathFillType(fillType)
    self:ensureSwathFillTypes()
    return self.swathFillTypes[fillType] ~= nil
end

-- Lazy so it works during savegame load (before onStartMission), where the
-- ground tracker files loaded piles by fill type.
function MoistureSystem:ensureSwathFillTypes()
    if self.swathFillTypes == nil then
        self:initializeSwathFillTypes()
    end
end

---
-- Get the default moisture for silo-loaded crops
-- Uses current field moisture as baseline
-- @return moisture level (0-1 scale)
---
function MoistureSystem:getDefaultMoisture()
    return self.currentMoisturePercent
end

function MoistureSystem:initializeSwathFillTypes()
    self.swathFillTypes = {}
    local converter = g_fruitTypeManager:getConverterDataByName("COMBINE_MOWER")
    if converter == nil then return end

    for fruitTypeIndex, conversion in pairs(converter) do
        local fruitType = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
        if fruitType and fruitType.fillType then
            self.swathFillTypes[conversion.fillTypeIndex] = fruitType.fillType.index
        end
    end
end

function MoistureSystem:onStartMission()
    CropValueMap.initialize()
    CropValueMap.initializeQualityBands()
    local ms = g_currentMission.MoistureSystem
    ms:initializeSwathFillTypes()
    ms:setHeights()
    ms.missionStarted = true

    if g_currentMission:getIsServer() then
        g_messageCenter:subscribe(MessageType.HOUR_CHANGED, MoistureSystem.onHourChanged, ms)
        ms:initializeQualityFromMoisture()

        -- Safety net for the PlaceableSystem:addPlaceable hook: catches any storage heap
        -- store placed before our hook was installed. attach() is idempotent.
        for _, placeable in pairs(g_currentMission.placeableSystem.placeables) do
            MSStorageHeapExtension.attach(placeable)
        end
    end

    if g_currentMission:getIsServer() then
        -- Initialize mod on new game
        if not ms.didLoadFromXML then
            ms:firstLoad()
        else
            local loadedGridSize = g_currentMission.groundPropertyTracker.loadedGridSize
            if loadedGridSize ~= GroundPropertyTracker.GRID_SIZE then
                print(string.format(
                    "GroundPropertyTracker: Grid size changed from %d to %d, converting saved data...",
                    loadedGridSize, GroundPropertyTracker.GRID_SIZE
                ))
                g_currentMission.groundPropertyTracker:convertGridCells(loadedGridSize, GroundPropertyTracker.GRID_SIZE)
            end
        end

        -- Convert rotting bales in storage to live storage (after rotting data is loaded)
        MSPlaceableObjectStorageExtension.convertRottingBalesToLiveStorage()
    end
end

function MoistureSystem:onHourChanged()
    if not g_currentMission:getIsServer() then return end

    local decayMultiplier = self.settings.qualityDecayMultiplier or 1.0

    for _, fillTypes in pairs(self.objectInfo) do
        for fillTypeName, info in pairs(fillTypes) do
            local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
            if fillTypeIndex and info.moisture and info.quality then
                local _, idealMax = CropValueMap.getIdealRange(fillTypeIndex)
                if idealMax and info.moisture > idealMax then
                    local overshoot = info.moisture - idealMax
                    local degradation = self.QUALITY_DECAY_RATE * overshoot * 100 * decayMultiplier * self:getScaleFactor()
                    info.quality = math.max(0, info.quality - degradation)
                end
            end
        end
    end

    if g_currentMission.groundPropertyTracker then
        g_currentMission.groundPropertyTracker:degradeQuality(self.QUALITY_DECAY_RATE, decayMultiplier)
    end

    if g_currentMission.dryingSystem then
        g_currentMission.dryingSystem:onHourChanged()
    end

    if g_currentMission.witheringSystem and self.settings.witheringEnabled then
        g_currentMission.witheringSystem:onHourChanged()
    end

    if g_currentMission.irrigationSystem then
        g_currentMission.irrigationSystem:onHourChanged()
    end

    if self.moistureLogEnabled then
        self:logMoistureSample()
    end
end

function MoistureSystem:loadFromXMLFile()
    if not g_currentMission:getIsServer() then return end

    local savegameFolderPath = g_currentMission.missionInfo.savegameDirectory
    if savegameFolderPath == nil then
        savegameFolderPath = ('%ssavegame%d'):format(getUserProfileAppPath(), g_currentMission.missionInfo.savegameIndex)
    end
    savegameFolderPath = savegameFolderPath .. "/"

    if fileExists(savegameFolderPath .. MoistureSystem.SaveKey .. ".xml") then
        local xmlFile = loadXMLFile(MoistureSystem.SaveKey, savegameFolderPath .. MoistureSystem.SaveKey .. ".xml")

        -- Load current moisture level
        local currentMoisture = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. "#currentMoisturePercent")
        if currentMoisture then
            self.currentMoisturePercent = currentMoisture
        end

        -- Load settings
        local weatherProfile = getXMLString(xmlFile, MoistureSystem.SaveKey .. ".settings#weatherProfile")
        if weatherProfile then
            self.settings.weatherProfile = weatherProfile
        end

        local lossMultiplier = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#moistureLossMultiplier")
        if lossMultiplier then
            self.settings.moistureLossMultiplier = lossMultiplier
        end

        local gainMultiplier = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#moistureGainMultiplier")
        if gainMultiplier then
            self.settings.moistureGainMultiplier = gainMultiplier
        end

        -- Saves from before the 4-8% range carry values as low as 1%, which no
        -- longer reaches the hay threshold in a sensible number of passes. Any
        -- out-of-range value is migrated up to the current default.
        local teddingReduction = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#teddingMoistureReduction")
        if teddingReduction and teddingReduction >= 0.04 then
            self.settings.teddingMoistureReduction = teddingReduction
        end

        local hayConversionThreshold = getXMLFloat(xmlFile,
            MoistureSystem.SaveKey .. ".settings#hayConversionThreshold")
        if hayConversionThreshold then
            self.settings.hayConversionThreshold = hayConversionThreshold
        end

        local witheringEnabled = getXMLBool(xmlFile, MoistureSystem.SaveKey .. ".settings#witheringEnabled")
        if witheringEnabled ~= nil then
            self.settings.witheringEnabled = witheringEnabled
        end

        local baleRotEnabled = getXMLBool(xmlFile, MoistureSystem.SaveKey .. ".settings#baleRotEnabled")
        if baleRotEnabled ~= nil then
            self.settings.baleRotEnabled = baleRotEnabled
        end

        local baleRotRate = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#baleRotRate")
        if baleRotRate then
            self.settings.baleRotRate = baleRotRate
        end

        local baleExposureDecayRate = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#baleExposureDecayRate")
        if baleExposureDecayRate then
            self.settings.baleExposureDecayRate = baleExposureDecayRate
        end

        local qualityDecayMultiplier = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#qualityDecayMultiplier")
        if qualityDecayMultiplier then
            self.settings.qualityDecayMultiplier = qualityDecayMultiplier
        end


        local dryingSpeed = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#dryingSpeed")
        if dryingSpeed then
            self.settings.dryingSpeed = dryingSpeed
        end

        local sellDryingChargeRate = getXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#sellDryingChargeRate")
        if sellDryingChargeRate then
            self.settings.sellDryingChargeRate = sellDryingChargeRate
        end

        local showFieldMoisture = getXMLBool(xmlFile, MoistureSystem.SaveKey .. ".settings#showFieldMoisture")
        if showFieldMoisture ~= nil then
            self.settings.showFieldMoisture = showFieldMoisture
        end

        local moistureMeterReporting = getXMLInt(xmlFile, MoistureSystem.SaveKey .. ".settings#moistureMeterReporting")
        if moistureMeterReporting then
            self.settings.moistureMeterReporting = moistureMeterReporting
        end

        local overrideWeather = getXMLBool(xmlFile, MoistureSystem.SaveKey .. ".settings#overrideWeather")
        if overrideWeather ~= nil then
            self.settings.overrideWeather = overrideWeather
        end

        local irrigationCostMultiplier = getXMLFloat(xmlFile,
            MoistureSystem.SaveKey .. ".settings#irrigationCostMultiplier")
        if irrigationCostMultiplier then
            self.settings.irrigationCostMultiplier = irrigationCostMultiplier
        end

        local irrigationContractors = getXMLInt(xmlFile,
            MoistureSystem.SaveKey .. ".settings#irrigationContractors")
        if irrigationContractors then
            self.settings.irrigationContractors = irrigationContractors
        end

        local irrigationContractorCapacity = getXMLInt(xmlFile,
            MoistureSystem.SaveKey .. ".settings#irrigationContractorCapacity")
        if irrigationContractorCapacity then
            self.settings.irrigationContractorCapacity = irrigationContractorCapacity
        end

        if g_currentMission.groundPropertyTracker then
            g_currentMission.groundPropertyTracker:loadFromXMLFile(xmlFile, MoistureSystem.SaveKey)
        end

        if g_currentMission.baleRottingSystem then
            g_currentMission.baleRottingSystem:loadFromXMLFile(xmlFile, MoistureSystem.SaveKey)
        end

        if g_currentMission.dryingSystem then
            g_currentMission.dryingSystem:loadFromXMLFile(xmlFile, MoistureSystem.SaveKey)
        end

        if g_currentMission.irrigationSystem then
            g_currentMission.irrigationSystem:loadFromXMLFile(xmlFile, MoistureSystem.SaveKey)
        end

        -- Load object info data (moisture + quality)
        local i = 0
        while true do
            local objectKey = string.format("%s.objectMoisture.object(%d)", MoistureSystem.SaveKey, i)
            if not hasXMLProperty(xmlFile, objectKey) then
                break
            end

            local uniqueId = getXMLString(xmlFile, objectKey .. "#uniqueId")

            if uniqueId then
                local j = 0
                while true do
                    local fillTypeKey = string.format("%s.fillType(%d)", objectKey, j)

                    if not hasXMLProperty(xmlFile, fillTypeKey) then
                        break
                    end

                    local fillTypeName = getXMLString(xmlFile, fillTypeKey .. "#name")
                    local moisture = getXMLFloat(xmlFile, fillTypeKey .. "#moisture")

                    if fillTypeName and moisture then
                        if self.objectInfo[uniqueId] == nil then
                            self.objectInfo[uniqueId] = {}
                        end
                        local quality = getXMLFloat(xmlFile, fillTypeKey .. "#quality")
                        self.objectInfo[uniqueId][fillTypeName] = { moisture = moisture, quality = quality }
                    end

                    j = j + 1
                end
            end

            i = i + 1
        end

        -- Load storage bale uniqueId mappings
        i = 0
        while true do
            local storageKey = string.format("%s.storageBales.bale(%d)", MoistureSystem.SaveKey, i)
            if not hasXMLProperty(xmlFile, storageKey) then
                break
            end

            local placeableId = getXMLString(xmlFile, storageKey .. "#placeableId")
            local objectIndex = getXMLInt(xmlFile, storageKey .. "#objectIndex") -- 0-based
            local uniqueId = getXMLString(xmlFile, storageKey .. "#uniqueId")

            if placeableId and objectIndex ~= nil and uniqueId then
                -- Store mapping to apply when loading storage (will be done by loadFromXMLFile override)
                if not self.pendingStorageBaleIds then
                    self.pendingStorageBaleIds = {}
                end
                if not self.pendingStorageBaleIds[placeableId] then
                    self.pendingStorageBaleIds[placeableId] = {}
                end
                self.pendingStorageBaleIds[placeableId][objectIndex] = uniqueId
            end

            i = i + 1
        end

        if g_currentMission.WeatherProfileSystem then
            g_currentMission.WeatherProfileSystem:loadFromXMLFile(xmlFile, MoistureSystem.SaveKey)
        end

        self.didLoadFromXML = true
        delete(xmlFile)
    end
end

function MoistureSystem:saveToXmlFile()
    if not g_currentMission:getIsServer() then return end

    local savegameFolderPath = g_currentMission.missionInfo.savegameDirectory .. "/"
    if savegameFolderPath == nil then
        savegameFolderPath = ('%ssavegame%d'):format(getUserProfileAppPath(),
            g_currentMission.missionInfo.savegameIndex .. "/")
    end

    local xmlFile = createXMLFile(MoistureSystem.SaveKey, savegameFolderPath .. MoistureSystem.SaveKey .. ".xml",
        MoistureSystem.SaveKey)

    local ms = g_currentMission.MoistureSystem

    -- Save current moisture level
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. "#currentMoisturePercent", ms.currentMoisturePercent)
    -- Save settings
    setXMLString(xmlFile, MoistureSystem.SaveKey .. ".settings#weatherProfile", ms.settings.weatherProfile)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#moistureLossMultiplier", ms.settings
        .moistureLossMultiplier)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#moistureGainMultiplier", ms.settings
        .moistureGainMultiplier)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#teddingMoistureReduction", ms.settings
        .teddingMoistureReduction)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#hayConversionThreshold", ms.settings.hayConversionThreshold)
    setXMLBool(xmlFile, MoistureSystem.SaveKey .. ".settings#witheringEnabled", ms.settings.witheringEnabled)
    setXMLBool(xmlFile, MoistureSystem.SaveKey .. ".settings#baleRotEnabled", ms.settings.baleRotEnabled)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#baleRotRate", ms.settings.baleRotRate)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#baleExposureDecayRate", ms.settings.baleExposureDecayRate)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#qualityDecayMultiplier", ms.settings.qualityDecayMultiplier)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#dryingSpeed", ms.settings.dryingSpeed)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#sellDryingChargeRate", ms.settings.sellDryingChargeRate)
    setXMLBool(xmlFile, MoistureSystem.SaveKey .. ".settings#showFieldMoisture", ms.settings.showFieldMoisture)
    setXMLInt(xmlFile, MoistureSystem.SaveKey .. ".settings#moistureMeterReporting", ms.settings.moistureMeterReporting)
    setXMLBool(xmlFile, MoistureSystem.SaveKey .. ".settings#overrideWeather", ms.settings.overrideWeather)
    setXMLFloat(xmlFile, MoistureSystem.SaveKey .. ".settings#irrigationCostMultiplier",
        ms.settings.irrigationCostMultiplier)
    setXMLInt(xmlFile, MoistureSystem.SaveKey .. ".settings#irrigationContractors",
        ms.settings.irrigationContractors)
    setXMLInt(xmlFile, MoistureSystem.SaveKey .. ".settings#irrigationContractorCapacity",
        ms.settings.irrigationContractorCapacity)

    if g_currentMission.WeatherProfileSystem then
        g_currentMission.WeatherProfileSystem:saveToXMLFile(xmlFile, MoistureSystem.SaveKey)
    end

    if g_currentMission.groundPropertyTracker then
        g_currentMission.groundPropertyTracker:saveToXMLFile(xmlFile, MoistureSystem.SaveKey)
    end

    if g_currentMission.baleRottingSystem then
        g_currentMission.baleRottingSystem:saveToXMLFile(xmlFile, MoistureSystem.SaveKey)
    end

    if g_currentMission.dryingSystem then
        g_currentMission.dryingSystem:saveToXMLFile(xmlFile, MoistureSystem.SaveKey)
    end

    if g_currentMission.irrigationSystem then
        g_currentMission.irrigationSystem:saveToXMLFile(xmlFile, MoistureSystem.SaveKey)
    end

    -- Save storage bale uniqueId mappings (can't save in storage XML due to schema restrictions)
    -- Only save bales that have rotting data
    local storageIndex = 0
    for _, placeable in pairs(g_currentMission.placeableSystem.placeables) do
        if placeable.spec_objectStorage then
            local spec = placeable.spec_objectStorage
            if spec.storedObjects then
                for objectIndex, abstractObject in ipairs(spec.storedObjects) do
                    local baleUniqueId = nil
                    if abstractObject.baleObject then
                        baleUniqueId = abstractObject.baleObject.uniqueId
                    elseif abstractObject.baleAttributes and abstractObject.baleAttributes.uniqueId then
                        baleUniqueId = abstractObject.baleAttributes.uniqueId
                    end

                    -- Only save if bale has rotting data
                    if baleUniqueId and g_currentMission.baleRottingSystem.baleRainExposureTimes[baleUniqueId] then
                        local storageKey = string.format("%s.storageBales.bale(%d)", MoistureSystem.SaveKey, storageIndex)
                        setXMLString(xmlFile, storageKey .. "#placeableId", placeable.uniqueId)
                        setXMLInt(xmlFile, storageKey .. "#objectIndex", objectIndex - 1) -- 0-based for consistency
                        setXMLString(xmlFile, storageKey .. "#uniqueId", baleUniqueId)
                        storageIndex = storageIndex + 1
                    end
                end
            end
        end
    end

    -- Save object info data (moisture + quality)
    local i = 0
    for uniqueId, fillTypes in pairs(ms.objectInfo) do
        local objectKey = string.format("%s.objectMoisture.object(%d)", MoistureSystem.SaveKey, i)
        setXMLString(xmlFile, objectKey .. "#uniqueId", uniqueId)

        local j = 0
        for fillTypeName, info in pairs(fillTypes) do
            local fillTypeKey = string.format("%s.fillType(%d)", objectKey, j)

            setXMLString(xmlFile, fillTypeKey .. "#name", fillTypeName)
            setXMLFloat(xmlFile, fillTypeKey .. "#moisture", info.moisture)
            setXMLFloat(xmlFile, fillTypeKey .. "#quality", info.quality)

            j = j + 1
        end

        i = i + 1
    end

    saveXMLFile(xmlFile)
    delete(xmlFile)
end

function MoistureSystem:syncToClients()
    if not g_currentMission:getIsServer() then return end

    if self.moistureDirty then
        g_server:broadcastEvent(MoistureUpdateEvent.new(self.currentMoisturePercent))
        self.moistureDirty = false
    end
end

-- Request object moisture data from server (client-side, called by HUD extensions)
function MoistureSystem:ensureObjectMoistureLoaded(object)
    if g_currentMission:getIsServer() then return end
    if object == nil or object.uniqueId == nil then return end

    local uniqueId = object.uniqueId
    local ts = self.objectMoistureTimestamps[uniqueId]
    if ts ~= nil and g_time - ts < 3000 then return end
    if self.pendingObjectRequests[uniqueId] then return end

    self.pendingObjectRequests[uniqueId] = true
    local objectId = NetworkUtil.getObjectId(object)
    if objectId ~= nil then
        g_client:getServerConnection():sendEvent(ObjectMoistureRequestEvent.new(objectId))
    end
end

function MoistureSystem:sendInitialClientState(connection, user, farm)
    connection:sendEvent(MSInitialClientStateEvent.new(farm))
end

---
-- Write MoistureSystem state for initial client sync
-- @param streamId: Network stream ID
-- @param connection: Network connection
---
function MoistureSystem:writeInitialClientState(streamId, connection)
    streamWriteFloat32(streamId, self.currentMoisturePercent)
    streamWriteString(streamId, self.settings.weatherProfile or "ukwest")
    streamWriteFloat32(streamId, self.settings.moistureLossMultiplier)
    streamWriteFloat32(streamId, self.settings.moistureGainMultiplier)
    streamWriteFloat32(streamId, self.settings.teddingMoistureReduction)
    streamWriteFloat32(streamId, self.settings.hayConversionThreshold)
    streamWriteBool(streamId, self.settings.witheringEnabled)
    streamWriteBool(streamId, self.settings.baleRotEnabled)
    streamWriteFloat32(streamId, self.settings.baleRotRate)
    streamWriteFloat32(streamId, self.settings.baleExposureDecayRate)
    streamWriteFloat32(streamId, self.settings.qualityDecayMultiplier)
    streamWriteFloat32(streamId, self.settings.dryingSpeed)
    streamWriteFloat32(streamId, self.settings.sellDryingChargeRate)
    streamWriteBool(streamId, self.settings.showFieldMoisture)
    streamWriteInt32(streamId, self.settings.moistureMeterReporting)
    streamWriteBool(streamId, self.settings.overrideWeather)
    streamWriteFloat32(streamId, self.settings.irrigationCostMultiplier)
    streamWriteInt32(streamId, self.settings.irrigationContractors)
    streamWriteInt32(streamId, self.settings.irrigationContractorCapacity)
end

---
-- Read MoistureSystem state for initial client sync
-- @param streamId: Network stream ID
-- @param connection: Network connection
---
function MoistureSystem:readInitialClientState(streamId, connection)
    self.currentMoisturePercent = streamReadFloat32(streamId)
    local weatherProfile = streamReadString(streamId)
    local profileChanged = weatherProfile ~= self.settings.weatherProfile
    self.settings.weatherProfile = weatherProfile
    self.settings.moistureLossMultiplier = streamReadFloat32(streamId)
    self.settings.moistureGainMultiplier = streamReadFloat32(streamId)
    self.settings.teddingMoistureReduction = streamReadFloat32(streamId)
    self.settings.hayConversionThreshold = streamReadFloat32(streamId)
    self.settings.witheringEnabled = streamReadBool(streamId)
    self.settings.baleRotEnabled = streamReadBool(streamId)
    self.settings.baleRotRate = streamReadFloat32(streamId)
    self.settings.baleExposureDecayRate = streamReadFloat32(streamId)
    self.settings.qualityDecayMultiplier = streamReadFloat32(streamId)
    self.settings.dryingSpeed = streamReadFloat32(streamId)
    self.settings.sellDryingChargeRate = streamReadFloat32(streamId)
    self.settings.showFieldMoisture = streamReadBool(streamId)
    self.settings.moistureMeterReporting = streamReadInt32(streamId)
    self.settings.overrideWeather = streamReadBool(streamId)
    self.settings.irrigationCostMultiplier = streamReadFloat32(streamId)
    self.settings.irrigationContractors = streamReadInt32(streamId)
    self.settings.irrigationContractorCapacity = streamReadInt32(streamId)

    local wps = g_currentMission.WeatherProfileSystem
    if wps and profileChanged then wps:setActiveProfile(weatherProfile) end

    -- Update settings UI controls
    for _, id in pairs(MoistureSettings.menuItems) do
        local menuOption = MoistureSettings.CONTROLS[id]
        if menuOption then
            local isAdmin = g_currentMission:getIsServer() or g_currentMission.isMasterUser
            local newState = MoistureSettings.getStateIndex(id)
            if menuOption:getState() ~= newState then
                menuOption:setState(newState)
            end
            menuOption:setDisabled(not isAdmin)
        end
    end

    -- Clear moisture cache since we just got new data
    self:invalidateMoistureCache()
end


function MoistureSystem.ShowMoistureGUI()
    if g_gui.currentGui == nil then
        -- g_currentMission.MoistureSystem:loadGUI() -- Useful when developing UI
        g_gui:showGui("MoistureGui")
    end
end

local function addPlayerActionEvents(self, superFunc, ...)
    superFunc(self, ...)
    local _, id = g_inputBinding:registerActionEvent(InputAction.MOISTURE_MENU, self,
        MoistureSystem.ShowMoistureGUI, false, true, false,
        true)
    g_inputBinding:setActionEventTextVisibility(id, false)

end


function MoistureSystem.installSaveHook()
    if MoistureSystem.saveHookInstalled then
        return
    end

    -- Mission00.saveSavegame is inherited from FSBaseMission via metatable, so it is
    -- ALWAYS non-nil even when Mission00 has no override of its own. Checking it directly
    -- (without rawget) would make us always shadow Mission00, permanently orphaning any
    -- mod that later hooks FSBaseMission.saveSavegame (the standard convention most mods
    -- use, e.g. inside FSBaseMission.onStartMission). Only target Mission00 if another mod
    -- has already put its own property there — otherwise stay on FSBaseMission so we remain
    -- part of the shared chain.
    local target = FSBaseMission
    if Mission00 ~= nil and rawget(Mission00, "saveSavegame") ~= nil then
        target = Mission00
    end

    target.saveSavegame = Utils.appendedFunction(target.saveSavegame, MoistureSystem.saveToXmlFile)
    MoistureSystem.saveHookInstalled = true
end


FSBaseMission.sendInitialClientState = Utils.appendedFunction(FSBaseMission.sendInitialClientState,
    MoistureSystem.sendInitialClientState)
MoistureSystem.installSaveHook()
FSBaseMission.onStartMission = Utils.appendedFunction(FSBaseMission.onStartMission, MoistureSystem.onStartMission)
PlayerInputComponent.registerGlobalPlayerActionEvents = Utils.overwrittenFunction(
    PlayerInputComponent.registerGlobalPlayerActionEvents, addPlayerActionEvents)
addModEventListener(MoistureSystem)
