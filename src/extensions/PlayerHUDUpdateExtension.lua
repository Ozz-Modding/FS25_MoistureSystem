---
-- PlayerHUDUpdateExtension
-- Extends PlayerHUDUpdater to display moisture information for fields and filltype piles
---

MSPlayerHUDExtension = {}

---
-- Hook into PlayerInputComponent to track where the player is looking for filltype detection
-- This ensures setCurrentRaycastFillTypeCoords is called with the player's look ray
---
function MSPlayerHUDExtension:updatePlayerInput()
    if not self.player.isOwner or g_inputBinding:getContextName() ~= PlayerInputComponent.INPUT_CONTEXT_NAME then
        return
    end

    local x, y, z, dirX, dirY, dirZ = self.player:getLookRay()

    if x == nil or y == nil or z == nil or dirX == nil or dirY == nil or dirZ == nil then
        return
    end

    self.player.hudUpdater:setCurrentRaycastFillTypeCoords(x, y, z, dirX, dirY, dirZ)
end

PlayerInputComponent.update = Utils.appendedFunction(PlayerInputComponent.update, MSPlayerHUDExtension.updatePlayerInput)

---
-- Appended to getFillLevelInformation to show moisture and grade on vehicle fill level HUD
-- After the original chain populates fillLevelData, we update infoText for fill types with moisture data
-- Result: "Wheat (12.1% D) ——— 78%" instead of "Wheat ——— 78%"
-- Note: receives (self, superFunc, display) because FillUnit is in a SpecializationUtil overwrite chain
---
function MSPlayerHUDExtension:getFillLevelInformationAppended(_, display)
    local moistureSystem = g_currentMission.MoistureSystem
    if moistureSystem == nil or self.uniqueId == nil then
        return
    end

    if display == nil or display.fillLevelData == nil then
        return
    end

    moistureSystem:ensureObjectMoistureLoaded(self)
    local objectData = moistureSystem.objectInfo[self.uniqueId]
    if objectData == nil then
        return
    end

    for _, data in ipairs(display.fillLevelData) do
        if data.isValid and data.fillType ~= nil and data.fillType ~= FillType.UNKNOWN then
            local fillTypeName = g_fillTypeManager:getFillTypeNameByIndex(data.fillType)
            if fillTypeName ~= nil then
                local infoEntry = objectData[fillTypeName]
                if infoEntry ~= nil then
                    local moistureText = MSPlayerHUDExtension.formatMoistureInfoText(fillTypeName, infoEntry.moisture, infoEntry.quality)
                    if moistureText ~= nil then
                        if data.infoText ~= nil then
                            data.infoText = moistureText .. " " .. data.infoText
                        else
                            data.infoText = moistureText
                        end
                    end
                end
            end
        end
    end
end

FillUnit.getFillLevelInformation = Utils.appendedFunction(
    FillUnit.getFillLevelInformation,
    MSPlayerHUDExtension.getFillLevelInformationAppended
)

---
-- Format moisture info text for the fill level HUD (compact format)
-- @param fillTypeName: The filltype name string (used for grade lookup)
-- @param moisture: Moisture value (0-1 scale)
-- @return Formatted string like "12.1% | 74% (Grade B)" or "12.1%" for non-graded types, or nil
---
local GRADE_LABELS = { [1] = "A", [2] = "B", [3] = "C", [4] = "D" }

local function gradeLabel(fillTypeName, quality)
    if fillTypeName == nil or quality == nil then return nil end
    local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
    if fillTypeIndex == nil then return nil end
    local grade = CropValueMap.getQualityGrade(fillTypeIndex, quality)
    return grade and GRADE_LABELS[grade]
end

function MSPlayerHUDExtension.formatMoistureInfoText(fillTypeName, moisture, quality)
    if moisture == nil then
        return nil
    end

    local moistureText = string.format("%.1f%%", moisture * 100)
    if quality ~= nil then
        local label = gradeLabel(fillTypeName, quality)
        local qualityStr = string.format("%d%%", math.floor(quality))
        if label then
            qualityStr = qualityStr .. "(" .. label .. ")"
        end
        moistureText = moistureText .. "/" .. qualityStr
    end

    return moistureText
end

---
-- Format moisture value with grade for display
-- @param fillTypeIndex: The filltype index
-- @param moisture: Moisture value (0-1 scale)
-- @return Formatted string with moisture percentage and grade if applicable
---
function MSPlayerHUDExtension.formatMoistureText(moisture)
    return string.format("%.1f%%", moisture * 100)
end

function MSPlayerHUDExtension.formatQualityText(quality, fillTypeName)
    if quality == nil then return nil end
    local label = gradeLabel(fillTypeName, quality)
    if label then
        return string.format("%d%% (%s)", math.floor(quality), label)
    end
    return string.format("%d%%", math.floor(quality))
end

---
-- Show field moisture information when standing on a field
-- Appended to PlayerHUDUpdater.showFieldInfo
---
function MSPlayerHUDExtension:showFieldInfo(x, z)
    local moistureSystem = g_currentMission.MoistureSystem
    if moistureSystem == nil then return end

    -- The HUD runs from the moment the player spawns, which on an MP client is well
    -- before onStartMission. Until then there is no terrain sample and no synced
    -- moisture, so show nothing rather than a placeholder number.
    if not moistureSystem.missionStarted then return end

    if self.fieldInfo.groundType == FieldGroundType.NONE then return end

    if not moistureSystem.settings.showFieldMoisture then return end

    if self.moistureBox == nil then
        self.moistureBox = g_currentMission.hud.infoDisplay:createBox(InfoDisplayKeyValueBox)
    end

    local box = self.moistureBox
    if box == nil then return end

    box:clear()
    box:setTitle(g_i18n:getText("moistureSystem_fieldInfo"))

    local fieldMoisture = moistureSystem:getMoistureAtPosition(x, z)
    box:addLine(
        g_i18n:getText("moistureSystem_fieldInfo"),
        string.format("%.1f%%", fieldMoisture * 100)
    )

    -- The line above keeps showing the real total. Break out how much of it was
    -- bought only when this farmland actually has a live boost, so a player who
    -- never irrigates sees no change at all.
    local irrigation = g_currentMission.irrigationSystem
    if irrigation ~= nil and irrigation.anyActiveBoosts then
        local farmlandId = g_farmlandManager:getFarmlandIdAtWorldPosition(x, z)
        local boost = irrigation.boosts[farmlandId]
        if boost ~= nil then
            box:addLine(
                g_i18n:getText("moistureSystem_irrigationInfo"),
                string.format("+%.1f%%", boost.value * 100)
            )
        end
    end

    box:showNextFrame()
end

PlayerHUDUpdater.showFieldInfo = Utils.appendedFunction(PlayerHUDUpdater.showFieldInfo,
    MSPlayerHUDExtension.showFieldInfo)

---
-- Track raycast position for filltype lookup
---
function MSPlayerHUDExtension:setCurrentRaycastFillTypeCoords(x, y, z, dirX, dirY, dirZ)
    if x == nil or y == nil or z == nil then
        self.currentRaycastFillTypeCoords = nil
        return
    end

    -- Only update if coordinates changed
    if self.currentRaycastFillTypeCoords ~= nil then
        local curX, curY, curZ = unpack(self.currentRaycastFillTypeCoords)
        if curX == x and curY == y and curZ == z then
            return
        end
    end

    self.currentRaycastFillTypeCoords = { x, y, z }
end

PlayerHUDUpdater.setCurrentRaycastFillTypeCoords = MSPlayerHUDExtension.setCurrentRaycastFillTypeCoords

---
-- Show moisture information for filltype piles being looked at
---
function MSPlayerHUDExtension:showFillTypeInfo()
    if self.currentRaycastFillTypeCoords == nil then return end

    -- Initialize box on first use
    if self.fillTypeBox == nil then
        self.fillTypeBox = g_currentMission.hud.infoDisplay:createBox(InfoDisplayKeyValueBox)
    end

    local box = self.fillTypeBox
    if box == nil then return end

    local harvestTracker = g_currentMission.groundPropertyTracker
    if harvestTracker == nil then
        box:clear()
        self.msFillTypeBoxKey = nil
        return
    end

    local x, y, z = unpack(self.currentRaycastFillTypeCoords)

    -- Get filltype at this position (sample 2m x 2m area)
    local fillTypeIndex = DensityMapHeightUtil.getFillTypeAtArea(x, z, x - 1, z - 1, x + 1, z + 1)
    if fillTypeIndex == nil or fillTypeIndex == FillType.UNKNOWN then
        box:clear()
        self.msFillTypeBoxKey = nil
        return
    end

    -- Get pile properties from tracker
    local properties = harvestTracker:getPilePropertiesAtPosition(x, z, fillTypeIndex)
    if properties == nil then
        box:clear()
        self.msFillTypeBoxKey = nil
        return
    end

    local moisture = properties.moisture

    -- The box keeps its lines between frames; only rebuild them (strings, i18n lookups)
    -- when what they show has changed. Otherwise just keep it on screen.
    local key = self.msFillTypeBoxKey
    if key ~= nil and key.fillTypeIndex == fillTypeIndex and key.moisture == moisture
        and key.quality == properties.quality and key.volume == properties.volume then
        box:showNextFrame()
        return
    end
    self.msFillTypeBoxKey = {
        fillTypeIndex = fillTypeIndex,
        moisture = moisture,
        quality = properties.quality,
        volume = properties.volume
    }

    local fillTypeName = g_fillTypeManager:getFillTypeTitleByIndex(fillTypeIndex)

    box:clear()
    box:setTitle(fillTypeName)

    box:addLine(
        g_i18n:getText("moistureSystem_moisture"),
        MSPlayerHUDExtension.formatMoistureText(moisture)
    )
    if properties.quality then
        box:addLine(
            g_i18n:getText("moistureSystem_quality"),
            MSPlayerHUDExtension.formatQualityText(properties.quality)
        )
    end

    -- Show volume if available
    if properties.volume then
        box:addLine(
            g_i18n:getText("infohud_amount"),
            g_i18n:formatVolume(properties.volume, 0)
        )
    end

    box:showNextFrame()
end

PlayerHUDUpdater.showFillTypeInfo = MSPlayerHUDExtension.showFillTypeInfo

---
-- Call showFillTypeInfo in update loop
-- Appended to PlayerHUDUpdater.update
---
function MSPlayerHUDExtension:update(dt, x, y, z, rotY)
    self:showFillTypeInfo()
    self:showObjectMoistureInfo()
end

PlayerHUDUpdater.update = Utils.appendedFunction(PlayerHUDUpdater.update, MSPlayerHUDExtension.update)

---
-- Show moisture data for any object with stored moisture data
-- This catches silos, auger wagons, and other objects not covered by specific show methods
---
function MSPlayerHUDExtension:showObjectMoistureInfo()
    -- Only show if we have a valid object
    if self.object == nil or type(self.object) == "number" or self.object.uniqueId == nil then
        return
    end

    -- Skip if this is a vehicle/pallet that already shows info via their specific methods
    if self.isVehicle or self.isPallet then
        return
    end

    local moistureSystem = g_currentMission.MoistureSystem
    if moistureSystem == nil then
        return
    end

    -- A silo extension's grain lives in the parent silo's pool, under the parent's
    -- uniqueId (see MoistureSystem.getSiloStorages), so resolve before reading.
    local source = moistureSystem:getParentSiloForExtension(self.object) or self.object

    moistureSystem:ensureObjectMoistureLoaded(source)
    local objectData = moistureSystem.objectInfo[source.uniqueId]
    if objectData == nil then
        return
    end

    -- Initialize box on first use
    if self.objectMoistureBox == nil then
        self.objectMoistureBox = g_currentMission.hud.infoDisplay:createBox(InfoDisplayKeyValueBox)
    end

    local box = self.objectMoistureBox
    if box == nil then
        return
    end

    -- The box keeps its lines between frames, so only rebuild them (strings, i18n
    -- lookups) when the object or any of its numbers has changed.
    if self.msObjectBoxObject == self.object and self.msObjectBoxSource == source
        and MSPlayerHUDExtension.objectSnapshotMatches(self.msObjectBoxSnapshot, objectData) then
        if self.msObjectBoxHasData then
            box:showNextFrame()
        end
        return
    end
    self.msObjectBoxObject = self.object
    self.msObjectBoxSource = source
    self.msObjectBoxSnapshot = MSPlayerHUDExtension.takeObjectSnapshot(objectData)

    box:clear()

    -- Try to get a meaningful title
    local title = "Object"
    if self.object.getName ~= nil then
        title = self.object:getName()
    elseif self.object.configFileName ~= nil then
        title = self.object.configFileName:match("([^/]+)%.xml$") or "Object"
    end

    box:setTitle(title)

    local hasData = false
    for fillTypeName, infoEntry in pairs(objectData) do
        local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
        if fillTypeIndex then
            local fillType = g_fillTypeManager:getFillTypeByIndex(fillTypeIndex)
            if fillType then
                box:addLine(
                    fillType.title .. " " .. g_i18n:getText("moistureSystem_moisture"),
                    MSPlayerHUDExtension.formatMoistureText(infoEntry.moisture)
                )
                if infoEntry.quality then
                    box:addLine(
                        fillType.title .. " " .. g_i18n:getText("moistureSystem_quality"),
                        MSPlayerHUDExtension.formatQualityText(infoEntry.quality, fillTypeName)
                    )
                end
                hasData = true
            end
        end
    end

    self.msObjectBoxHasData = hasData
    if hasData then
        box:showNextFrame()
    end
end

PlayerHUDUpdater.showObjectMoistureInfo = MSPlayerHUDExtension.showObjectMoistureInfo

-- Copy of the numbers an object's HUD lines are built from: { entries = { [fillTypeName] =
-- { moisture, quality } }, count = n }. Plain values, so later changes to objectInfo
-- (mutated in place or replaced) show up as a mismatch.
function MSPlayerHUDExtension.takeObjectSnapshot(objectData)
    local entries, count = {}, 0
    for fillTypeName, infoEntry in pairs(objectData) do
        entries[fillTypeName] = { moisture = infoEntry.moisture, quality = infoEntry.quality }
        count = count + 1
    end
    return { entries = entries, count = count }
end

-- True if objectData still holds exactly the snapshot's fill types and values.
-- Allocation-free, so it is cheap to run every frame.
function MSPlayerHUDExtension.objectSnapshotMatches(snapshot, objectData)
    if snapshot == nil then return false end
    local count = 0
    for fillTypeName, infoEntry in pairs(objectData) do
        local saved = snapshot.entries[fillTypeName]
        if saved == nil or saved.moisture ~= infoEntry.moisture or saved.quality ~= infoEntry.quality then
            return false
        end
        count = count + 1
    end
    return count == snapshot.count
end

---
-- Show moisture data for vehicles/objects being looked at
-- Appended to PlayerHUDUpdater.showVehicleInfo
---
function MSPlayerHUDExtension:showVehicleInfo(vehicle)
    if vehicle == nil or vehicle.uniqueId == nil then
        return
    end

    local moistureSystem = g_currentMission.MoistureSystem
    moistureSystem:ensureObjectMoistureLoaded(vehicle)
    local objectData = moistureSystem.objectInfo[vehicle.uniqueId]
    if objectData == nil then
        return
    end

    local box = self.objectBox
    if box == nil then
        return
    end

    -- Add moisture data for each fillType stored in this object
    for fillTypeName, infoEntry in pairs(objectData) do
        local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
        if fillTypeIndex then
            local fillType = g_fillTypeManager:getFillTypeByIndex(fillTypeIndex)
            if fillType then
                box:addLine(
                    fillType.title .. " " .. g_i18n:getText("moistureSystem_moisture"),
                    MSPlayerHUDExtension.formatMoistureText(infoEntry.moisture)
                )
                if infoEntry.quality then
                    box:addLine(
                        fillType.title .. " " .. g_i18n:getText("moistureSystem_quality"),
                        MSPlayerHUDExtension.formatQualityText(infoEntry.quality, fillTypeName)
                    )
                end
            end
        end
    end
end

PlayerHUDUpdater.showVehicleInfo = Utils.appendedFunction(PlayerHUDUpdater.showVehicleInfo,
    MSPlayerHUDExtension.showVehicleInfo)

---
-- Show moisture data for pallets being looked at
-- Appended to PlayerHUDUpdater.showPalletInfo
---
function MSPlayerHUDExtension:showPalletInfo(pallet)
    if pallet == nil or pallet.uniqueId == nil then
        return
    end

    local moistureSystem = g_currentMission.MoistureSystem
    if moistureSystem == nil then
        return
    end

    moistureSystem:ensureObjectMoistureLoaded(pallet)
    local objectData = moistureSystem.objectInfo[pallet.uniqueId]
    if objectData == nil then
        return
    end

    local box = self.objectBox
    if box == nil then
        return
    end

    -- Add moisture data for each fillType stored in this object
    for fillTypeName, infoEntry in pairs(objectData) do
        local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
        if fillTypeIndex then
            local fillType = g_fillTypeManager:getFillTypeByIndex(fillTypeIndex)
            if fillType then
                box:addLine(
                    fillType.title .. " " .. g_i18n:getText("moistureSystem_moisture"),
                    MSPlayerHUDExtension.formatMoistureText(infoEntry.moisture)
                )
                if infoEntry.quality then
                    box:addLine(
                        fillType.title .. " " .. g_i18n:getText("moistureSystem_quality"),
                        MSPlayerHUDExtension.formatQualityText(infoEntry.quality, fillTypeName)
                    )
                end
            end
        end
    end
end

PlayerHUDUpdater.showPalletInfo = Utils.appendedFunction(PlayerHUDUpdater.showPalletInfo,
    MSPlayerHUDExtension.showPalletInfo)

---
-- Show rain exposure for bales being looked at
-- Appended to PlayerHUDUpdater.showBaleInfo
---
function MSPlayerHUDExtension:showBaleInfo(bale)
    if bale == nil or bale.uniqueId == nil then
        return
    end

    local box = self.objectBox
    if box == nil then
        return
    end

    -- Show rain exposure time and status if tracked
    local baleRottingSystem = g_currentMission.baleRottingSystem
    if baleRottingSystem ~= nil then
        baleRottingSystem:ensureBaleDataLoaded(bale)
        local baleData = baleRottingSystem.baleRainExposureTimes[bale.uniqueId]
        if baleData ~= nil and baleData.exposure > 0 then
            -- Only show exposure % if not rotting yet
            local isRotting = (baleData.status == BaleRottingSystem.BALE_STATUS.ROTTING_SLOWLY or
                baleData.status == BaleRottingSystem.BALE_STATUS.ROTTING or
                baleData.status == BaleRottingSystem.BALE_STATUS.ROTTING_QUICKLY)
            if not isRotting then
                local exposurePercent = (baleData.exposure / baleRottingSystem.SLOW_ROT_THRESHOLD) * 100
                box:addLine(
                    g_i18n:getText("moistureSystem_rainExposure"),
                    string.format("%.0f%%", exposurePercent)
                )
            end

            -- Show status (pre-computed in update loop)
            local statusTextMap = {
                [BaleRottingSystem.BALE_STATUS.GETTING_WET] = "moistureSystem_baleGettingWet",
                [BaleRottingSystem.BALE_STATUS.ROTTING_SLOWLY] = "moistureSystem_baleRottingSlowly",
                [BaleRottingSystem.BALE_STATUS.ROTTING] = "moistureSystem_baleRotting",
                [BaleRottingSystem.BALE_STATUS.ROTTING_QUICKLY] = "moistureSystem_baleRottingQuickly",
                [BaleRottingSystem.BALE_STATUS.DRYING] = "moistureSystem_baleDrying"
            }

            if baleData.status and statusTextMap[baleData.status] then
                local statusText = g_i18n:getText(statusTextMap[baleData.status])
                box:addLine(
                    g_i18n:getText("moistureSystem_baleStatus"),
                    statusText
                )
            end
        end
    end
end

PlayerHUDUpdater.showBaleInfo = Utils.appendedFunction(PlayerHUDUpdater.showBaleInfo,
    MSPlayerHUDExtension.showBaleInfo)

---
-- Clean up boxes on delete
-- Appended to PlayerHUDUpdater.delete
---
function MSPlayerHUDExtension:delete()
    if self.moistureBox ~= nil then
        g_currentMission.hud.infoDisplay:destroyBox(self.moistureBox)
    end
    if self.fillTypeBox ~= nil then
        g_currentMission.hud.infoDisplay:destroyBox(self.fillTypeBox)
    end
end

PlayerHUDUpdater.delete = Utils.appendedFunction(PlayerHUDUpdater.delete, MSPlayerHUDExtension.delete)
