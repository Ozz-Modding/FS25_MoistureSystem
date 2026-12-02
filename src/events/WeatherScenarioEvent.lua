-- Server -> clients: the weather scenario changed (January roll, or msSetScenario). Clients work
-- out their own temperatures from the active scenario (WeatherProfileSystem.installTemperatureHook),
-- so they need to hear about the switch rather than keep the one they joined with.
WeatherScenarioEvent = {}
local WeatherScenarioEvent_mt = Class(WeatherScenarioEvent, Event)

InitEventClass(WeatherScenarioEvent, "WeatherScenarioEvent")

function WeatherScenarioEvent.emptyNew()
    return Event.new(WeatherScenarioEvent_mt)
end

function WeatherScenarioEvent.new(activeScenarioId, nextYearScenarioId)
    local self = WeatherScenarioEvent.emptyNew()
    self.activeScenarioId = activeScenarioId
    self.nextYearScenarioId = nextYearScenarioId
    return self
end

function WeatherScenarioEvent:writeStream(streamId, connection)
    streamWriteString(streamId, self.activeScenarioId or "normal")
    streamWriteString(streamId, self.nextYearScenarioId or "")
end

function WeatherScenarioEvent:readStream(streamId, connection)
    self.activeScenarioId = streamReadString(streamId)
    local nextId = streamReadString(streamId)
    self.nextYearScenarioId = nextId ~= "" and nextId or nil
    self:run(connection)
end

function WeatherScenarioEvent:run(connection)
    if not connection:getIsServer() then return end  -- server -> client only
    local wps = g_currentMission.WeatherProfileSystem
    if wps then
        wps:setScenarioFromServer(self.activeScenarioId, self.nextYearScenarioId)
    end
end
