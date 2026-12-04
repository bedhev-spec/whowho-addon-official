-- Opt-in automatic target, mouseover and nameplate checks: each setting owns its client events.
local P = WhowhoPreview
local AutomaticChecks = {}

-- ports: register(event) -> bool, unregister(event), held(event) -> truthy when the invite listener owns the event.
-- Installed by Bootstrap so the A.* setters exist from the same moment as before.
function AutomaticChecks.install(ports)
    local A = P.manual
    local register, unregister, held = ports.register, ports.unregister, ports.held
    local function automaticSetting(key,events,available,onChanged)
        local enabled, generation, changing = false, 0, false
        local function get()
            return enabled, generation
        end
        local function set(value)
            if not A.store or changing then return false end
            if value == enabled then return true end
            if value and available and not available() then return false end
            changing = true
            if value then
                for _, event in ipairs(events) do
                    if not held(event) and not register(event) then
                        for _, registeredEvent in ipairs(events) do
                            if not held(registeredEvent) then unregister(registeredEvent) end
                        end
                        changing = false
                        return false
                    end
                end
            end
            enabled, generation = value, generation + 1
            P.db[key] = enabled
            if not enabled then
                for _, event in ipairs(events) do
                    if not held(event) then unregister(event) end
                end
            end
            -- A hook error must not lock the setting until reload: release it, then re-raise.
            local ok, err = true, nil
            if onChanged then ok, err = pcall(onChanged, enabled) end
            changing = false
            if not ok then error(err, 0) end
            return true
        end
        return get,set
    end
    A.automaticTargetEnabled,A.setAutomaticTarget=automaticSetting("automaticTarget",{"PLAYER_TARGET_CHANGED"})
    A.automaticMouseoverEnabled,A.setAutomaticMouseover=automaticSetting("automaticMouseover",{"UPDATE_MOUSEOVER_UNIT"},
        A.targetCheck.mouseoverAvailable,function(enabled)
            if not enabled then A.targetCheck.cancelMouseover() end
        end)
    A.automaticNameplatesEnabled,A.setAutomaticNameplates=automaticSetting("automaticNameplates",
        {"NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED"},A.nameplateCheck.available,function(enabled)
            P.Signals.emit("nameplateSettingChanged",enabled)
            local changed
            if enabled then changed=A.nameplateCheck.seed()
            else changed=A.nameplateCheck.cancel() end
            if changed then P.Signals.emit("friendsChanged") end
        end)
end

P.AutomaticChecks = AutomaticChecks
