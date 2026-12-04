MoistureSettingsEvent = {}
MoistureSettingsEvent_mt = Class(MoistureSettingsEvent, Event)

InitEventClass(MoistureSettingsEvent, "MoistureSettingsEvent")

function MoistureSettingsEvent.emptyNew()
    local self = Event.new(MoistureSettingsEvent_mt)
    return self
end

function MoistureSettingsEvent.new()
    local self = MoistureSettingsEvent.emptyNew()
    self.weatherProfile = g_currentMission.MoistureSystem.settings.weatherProfile
    self.moistureLossMultiplier = g_currentMission.MoistureSystem.settings.moistureLossMultiplier
    self.moistureGainMultiplier = g_currentMission.MoistureSystem.settings.moistureGainMultiplier
    self.teddingMoistureReduction = g_currentMission.MoistureSystem.settings.teddingMoistureReduction
    self.hayConversionThreshold = g_currentMission.MoistureSystem.settings.hayConversionThreshold
    self.baleRotEnabled = g_currentMission.MoistureSystem.settings.baleRotEnabled
    self.baleRotRate = g_currentMission.MoistureSystem.settings.baleRotRate
    self.baleExposureDecayRate = g_currentMission.MoistureSystem.settings.baleExposureDecayRate
    self.showFieldMoisture = g_currentMission.MoistureSystem.settings.showFieldMoisture
    self.moistureMeterReporting = g_currentMission.MoistureSystem.settings.moistureMeterReporting
    self.overrideWeather = g_currentMission.MoistureSystem.settings.overrideWeather
    self.irrigationCostMultiplier = g_currentMission.MoistureSystem.settings.irrigationCostMultiplier
    self.irrigationContractors = g_currentMission.MoistureSystem.settings.irrigationContractors
    self.irrigationContractorCapacity = g_currentMission.MoistureSystem.settings.irrigationContractorCapacity
    return self
end

function MoistureSettingsEvent:writeStream(streamId, connection)
    streamWriteString(streamId, self.weatherProfile)
    streamWriteFloat32(streamId, self.moistureLossMultiplier)
    streamWriteFloat32(streamId, self.moistureGainMultiplier)
    streamWriteFloat32(streamId, self.teddingMoistureReduction)
    streamWriteFloat32(streamId, self.hayConversionThreshold)
    streamWriteBool(streamId, self.baleRotEnabled)
    streamWriteFloat32(streamId, self.baleRotRate)
    streamWriteFloat32(streamId, self.baleExposureDecayRate)
    streamWriteBool(streamId, self.showFieldMoisture)
    streamWriteInt32(streamId, self.moistureMeterReporting)
    streamWriteBool(streamId, self.overrideWeather)
    streamWriteFloat32(streamId, self.irrigationCostMultiplier)
    streamWriteInt32(streamId, self.irrigationContractors)
    streamWriteInt32(streamId, self.irrigationContractorCapacity)
end

function MoistureSettingsEvent:readStream(streamId, connection)
    self.weatherProfile = streamReadString(streamId)
    self.moistureLossMultiplier = streamReadFloat32(streamId)
    self.moistureGainMultiplier = streamReadFloat32(streamId)
    self.teddingMoistureReduction = streamReadFloat32(streamId)
    self.hayConversionThreshold = streamReadFloat32(streamId)
    self.baleRotEnabled = streamReadBool(streamId)
    self.baleRotRate = streamReadFloat32(streamId)
    self.baleExposureDecayRate = streamReadFloat32(streamId)
    self.showFieldMoisture = streamReadBool(streamId)
    self.moistureMeterReporting = streamReadInt32(streamId)
    self.overrideWeather = streamReadBool(streamId)
    self.irrigationCostMultiplier = streamReadFloat32(streamId)
    self.irrigationContractors = streamReadInt32(streamId)
    self.irrigationContractorCapacity = streamReadInt32(streamId)
    self:run(connection)
end

function MoistureSettingsEvent:run(connection)
    local fromClient = not connection:getIsServer()

    if fromClient then
        -- The menu only greys controls out on the client, so the server has to enforce the
        -- same rules: no moistureSettings permission -> ignore the whole event; permission
        -- but not admin -> only the settings the menu lets them touch (the non-serverOnly
        -- ones) are taken, everything else keeps the server's current value.
        local mission = g_currentMission
        if not mission:getHasPlayerPermission(Farm.PERMISSION.MOISTURE_SETTINGS, connection) then
            return
        end
        local isAdmin = connection:getIsLocal() or mission.userManager:getIsConnectionMasterUser(connection)
        if not isAdmin then
            local current = mission.MoistureSystem.settings
            for id, def in pairs(MoistureSettings.SETTINGS) do
                if def.serverOnly and self[id] ~= nil then
                    self[id] = current[id]
                end
            end
        end
    end

    local wps = g_currentMission.WeatherProfileSystem
    local profileChanged = self.weatherProfile ~= g_currentMission.MoistureSystem.settings.weatherProfile
    local overrideChanged = self.overrideWeather ~= g_currentMission.MoistureSystem.settings.overrideWeather
    g_currentMission.MoistureSystem.settings.weatherProfile = self.weatherProfile
    g_currentMission.MoistureSystem.settings.overrideWeather = self.overrideWeather
    if wps and profileChanged then wps:setActiveProfile(self.weatherProfile) end
    if wps and overrideChanged and not profileChanged then wps:applyWeatherOverride(self.overrideWeather) end
    g_currentMission.MoistureSystem.settings.moistureLossMultiplier = self.moistureLossMultiplier
    g_currentMission.MoistureSystem.settings.moistureGainMultiplier = self.moistureGainMultiplier
    g_currentMission.MoistureSystem.settings.teddingMoistureReduction = self.teddingMoistureReduction
    g_currentMission.MoistureSystem.settings.hayConversionThreshold = self.hayConversionThreshold

    local baleRotWasEnabled = g_currentMission.MoistureSystem.settings.baleRotEnabled
    g_currentMission.MoistureSystem.settings.baleRotEnabled = self.baleRotEnabled
    if baleRotWasEnabled and not self.baleRotEnabled and g_currentMission.baleRottingSystem then
        g_currentMission.baleRottingSystem:clearAllBaleData()
    end
    g_currentMission.MoistureSystem.settings.baleRotRate = self.baleRotRate
    g_currentMission.MoistureSystem.settings.baleExposureDecayRate = self.baleExposureDecayRate
    g_currentMission.MoistureSystem.settings.showFieldMoisture = self.showFieldMoisture
    g_currentMission.MoistureSystem.settings.moistureMeterReporting = self.moistureMeterReporting
    g_currentMission.MoistureSystem.settings.irrigationCostMultiplier = self.irrigationCostMultiplier
    g_currentMission.MoistureSystem.settings.irrigationContractors = self.irrigationContractors
    g_currentMission.MoistureSystem.settings.irrigationContractorCapacity = self.irrigationContractorCapacity

    -- Broadcast after applying: new() reads the server's settings, so broadcasting first
    -- sent everyone the old values and reverted a remote admin's change.
    if fromClient then
        g_server:broadcastEvent(MoistureSettingsEvent.new())
    end

    if connection:getIsServer() then
        -- Update UI controls if they exist
        for _, id in pairs(MoistureSettings.menuItems) do
            local menuOption = MoistureSettings.CONTROLS[id]
            if menuOption then
                local isAdmin = g_currentMission:getIsServer() or g_currentMission.isMasterUser
                local newState = MoistureSettings.getStateIndex(id)
                -- Only update if state actually changed to prevent flicker
                if menuOption:getState() ~= newState then
                    menuOption:setState(newState)
                end
                menuOption:setDisabled(not isAdmin)
            end
        end
    end
end
