local _, GUF = ...

-- Keep the shared frame's high-frequency registrations scoped to displayed
-- units. A vehicle can temporarily supply Player's native unit token.
function GUF.RegisterUnitEvents(events)
    for _, event in ipairs({
        "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER",
        "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_PREDICTION",
        "UNIT_FLAGS", "UNIT_CLASSIFICATION_CHANGED", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW",
        "UNIT_POWER_BAR_HIDE", "UNIT_FACTION", "UNIT_CONNECTION", "UNIT_NAME_UPDATE", "UNIT_LEVEL",
        "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE",
        "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED"
    }) do
        events:RegisterUnitEvent(event, "player", "target", "pet", "vehicle")
    end
    events:RegisterUnitEvent("UNIT_TARGET", "target")
    events:RegisterUnitEvent("UNIT_PET", "player")
    events:RegisterEvent("PET_UI_UPDATE")
    events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    pcall(events.RegisterUnitEvent, events, "UNIT_POWER_POINT_CHARGE", "player")
    pcall(events.RegisterEvent, events, "COMBO_TARGET_CHANGED")
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "PLAYER_FLAGS_CHANGED", "PLAYER_GUILD_UPDATE",
        "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_LEVEL_UP", "PLAYER_UPDATE_RESTING",
        "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_EQUIPMENT_CHANGED",
        "GROUP_ROSTER_UPDATE", "RAID_TARGET_UPDATE", "PARTY_LEADER_CHANGED", "PORTRAITS_UPDATED",
        "ARENA_OPPONENT_UPDATE", "ARENA_PREP_OPPONENT_SPECIALIZATIONS", "PLAYER_SPECIALIZATION_CHANGED"
    }) do events:RegisterEvent(event) end
    for _, event in ipairs({ "PARTY_LOOT_METHOD_CHANGED", "PLAYER_ROLES_ASSIGNED", "READY_CHECK", "READY_CHECK_CONFIRM",
        "READY_CHECK_FINISHED", "INCOMING_RESURRECT_CHANGED", "WEAPON_ENCHANT_CHANGED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    if GUF.isRetail then
        events:RegisterUnitEvent("UNIT_AURA", "player", "target")
        for _, event in ipairs({ "RUNE_POWER_UPDATE", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED",
            "SPELLS_CHANGED", "INSPECT_READY" }) do events:RegisterEvent(event) end
    end
end

local function state(entry, portrait)
    if entry.artisticLayout and entry.artisticLayout.active then GUF.UpdateArtisticState(entry, portrait)
    elseif entry.flatLayout and entry.flatLayout.active then GUF.UpdateFlatState(entry, true, portrait)
    elseif entry.petBlizzard and entry.petBlizzard.active then GUF.UpdateBlizzardPetState(entry, true, portrait) end
end

local function portraitOnly(entry)
    local unit = entry.frame.unit or entry.unit
    local flat, pet = entry.flatLayout, entry.petBlizzard
    if entry.artisticLayout and entry.artisticLayout.active then GUF.UpdateArtisticPortrait(entry)
    elseif flat and flat.active and flat.geometry.portrait > 0 then GUF.SetArtisticPortraitTexture(flat.portrait, unit)
    elseif pet and pet.active and pet.presentation and pet.presentation.portrait then
        GUF.SetArtisticPortraitTexture(pet.presentation.portrait, unit)
    end
end

-- One dispatch for a burst of notifications. Store only dirty flags on the
-- three persistent entries. Always read the current unit at dispatch time.
local queued, threat
local function refresh(entry)
    local dirty = entry.valueChanges
    if not dirty or not dirty.pending then return end
    local all, colors, indicators = dirty.all, dirty.colors, dirty.indicators
    local health, power, mana = dirty.health, dirty.power, dirty.mana
    local prediction, threatText = dirty.prediction, dirty.threat
    local media, name, portrait = dirty.media, dirty.name, dirty.portrait
    local resources, amount, auras = dirty.resources, dirty.resourceAmount, dirty.auras
    local filters, automatic, cast = dirty.auraFilters, dirty.automatic, dirty.cast
    -- PET_UI_UPDATE can also fire without a unit change. Check after the
    -- native PetFrame handler and leave ordinary ability updates alone.
    if entry.unit == "pet" and (all or dirty.petUI) and not GUF.Secret(entry.frame.unit) then
        local displayed = entry.frame.unit or entry.unit
        if dirty.petUI and displayed ~= entry.lastPetUnit then
            all, portrait, auras, cast = true, true, true, true
        end
        entry.lastPetUnit = displayed
    end
    wipe(dirty)
    if not entry.initialized then return end
    if GUF.performance then GUF.performance.count("unit refresh " .. entry.unit) end
    if portrait and entry.artisticLayout then entry.artisticLayout.portraitDirty = true end
    if (resources or amount) and GUF.Runtime.Binding("layout", entry) and GUF.Presentation.Role(entry, "resources") then
        GUF.UpdateComboPoints(entry, nil, nil, not resources)
    end
    if (auras or filters) and GUF.Runtime.Binding("auras") then GUF.RefreshUnitAuras(entry.unit, auras) end
    if cast then GUF.RefreshCastForUnit(entry, true) end
    if media then GUF.ApplyBars(entry) end
    if (all or colors) and (not media or GUF.Presentation.Role(entry, "ownedBars")) then GUF.UpdateColors(entry, media) end
    if all or name then GUF.UpdateUnitName(entry) end
    if all or indicators then state(entry, portrait == true)
    else
        if portrait then portraitOnly(entry) end
        if automatic and entry.artisticLayout and entry.artisticLayout.active then GUF.UpdateAutomaticIndicators(entry) end
        if colors or name then
            if entry.flatLayout and entry.flatLayout.active then GUF.RefreshFlatName(entry, true)
            elseif entry.petBlizzard and entry.petBlizzard.active then GUF.RefreshBlizzardPetName(entry, true) end
        end
    end
    if entry.predictions and entry.predictions.created
        and (all or health or prediction or media or entry.predictions.dirty and (resources or amount or power)) then
        if media then entry.predictions.dirty = true end
        GUF.UpdatePredictionBars(entry, all or media)
    end
    -- The native name may arrive after a target switch. Only fields using
    -- that name (including a fallback) need another text-only refresh.
    if not (all or health or power or mana or prediction or threatText or name)
        or not GUF.Runtime.Binding("text", entry) then return end
    local h = GUF.BarTextDependencies(entry, "health")
    local p = GUF.BarTextDependencies(entry, "power")
    if all or health or (name and h.name) or (power and h.needsPower) or (mana and h.needsMana)
        or (prediction and h.prediction) or (threatText and h.needsThreat) then
        GUF.UpdateBarText(entry, "health", false, all or colors or media or not health)
    end
    if all or power or (name and p.name) or (health and p.needsHealth) or (mana and p.needsMana)
        or (prediction and p.prediction) or (threatText and p.needsThreat) then
        GUF.UpdateBarText(entry, "power", false, all or colors or media or not power)
    end
end

local function flush()
    queued = false
    local updateThreat = threat
    threat = nil
    for _, unit in ipairs(GUF.order) do
        local entry = GUF.frames[unit]
        if entry then refresh(entry) end
    end
    if updateThreat and GUF.Runtime.Binding("threat") then GUF.UpdateThreat() end
end

local function schedule()
    if not queued then queued = true; C_Timer.After(0, flush) end
end

function GUF.QueueUnitRefresh(entry, key)
    if not entry or not entry.initialized then return end
    -- Target OnShow and identity changes already request "all". Refresh the
    -- bound threat display once, after the name and bars have settled.
    if key == "all" and entry.unit == "target" then threat = true end
    entry.valueChanges = entry.valueChanges or {}
    entry.valueChanges.pending, entry.valueChanges[key] = true, true
    schedule()
end
local queue = GUF.QueueUnitRefresh

local function targetThreat()
    threat = true
    queue(GUF.frames.target, "threat")
    queue(GUF.frames.player, "threat")
    schedule()
end

local function powerChanged(entry, unit, token, maximum)
    if GUF.Secret(token) then token = nil end
    if unit ~= "vehicle" then GUF.ResourceEvent(unit, token, maximum) end
    if not entry then return end
    local _, primary = UnitPowerType(entry.frame.unit or entry.unit)
    if not token or GUF.Secret(primary) or not primary or token == primary then queue(entry, "power") end
    if token == "MANA" or not token then queue(entry, "mana") end
end

local function identity(entry)
    if not entry or not entry.initialized then return end
    queue(entry, "all")
    queue(entry, "portrait")
    if entry.unit ~= "pet" then queue(entry, "resources") end
    queue(entry, "auras")
end

local groupEvents = { GROUP_ROSTER_UPDATE = true, PARTY_LEADER_CHANGED = true, PLAYER_ROLES_ASSIGNED = true,
    PARTY_LOOT_METHOD_CHANGED = true, RAID_TARGET_UPDATE = true, READY_CHECK = true,
    READY_CHECK_CONFIRM = true, READY_CHECK_FINISHED = true, INCOMING_RESURRECT_CHANGED = true }
local function groupState()
    for _, entry in pairs(GUF.frames) do queue(entry, "indicators") end
end

function GUF.HandleUnitEvent(event, unit, token)
    if GUF.Secret(unit) then unit = nil end
    local player, target, pet = GUF.frames.player, GUF.frames.target, GUF.frames.pet
    local entry = GUF.IsManagedUnit(unit) and GUF.frames[unit]
    if unit == "vehicle" or unit == "player" or unit == "pet" then
        if GUF.Client.DisplaysUnit(player, unit) then entry = player
        elseif GUF.Client.DisplaysUnit(pet, unit) then entry = pet
        else entry = nil end
    end
    if event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
        powerChanged(entry, unit, token, event == "UNIT_MAXPOWER")
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        queue(entry, "health")
        if entry and not GUF.Presentation.Role(entry, "ownedBars") then queue(entry, "colors") end
        if GUF.isRetail then GUF.ResourceEvent(unit, "STAGGER") end
    elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
        queue(entry, "prediction")
    elseif event == "COMBO_TARGET_CHANGED" or event == "UNIT_POWER_POINT_CHARGE" then
        GUF.ResourceEvent("player", "COMBO_POINTS")
    elseif event == "RUNE_POWER_UPDATE" then
        GUF.ResourceEvent("player", "RUNES")
    elseif event == "UNIT_AURA" then
        GUF.ResourceEvent(unit, "AURA")
    elseif event == "UNIT_PORTRAIT_UPDATE" or event == "UNIT_MODEL_CHANGED" then
        queue(entry, "portrait")
    elseif event == "PORTRAITS_UPDATED" then
        for _, owner in pairs(GUF.frames) do queue(owner, "portrait") end
    elseif event == "PLAYER_TARGET_CHANGED" then
        GUF.ResetTargetResources()
        if not target or not target.initialized or not GUF.Runtime.Binding("text", target) then
            GUF.QueueRecovery("target-ready", target)
            GUF.Updates.Wake(true)
        end
        identity(target)
        if GUF.isForever and GUF.ComboPointUnit() == "player" then GUF.ResourceEvent("player", "COMBO_POINTS") end
        targetThreat()
    elseif event == "UNIT_TARGET" or event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" then
        queue(target, "colors")
        targetThreat()
    elseif event == "PET_UI_UPDATE" then
        queue(pet, "petUI")
    elseif event == "UNIT_PET" then
        if not pet or not pet.initialized or GUF.Layouts.NeedsLiveApply(pet) then
            GUF.QueueRecovery("pet-changed", pet)
            GUF.Updates.Wake(true)
        end
        identity(pet)
        queue(pet, "cast")
        queue(target, "colors")
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_INVENTORY_CHANGED" or event == "WEAPON_ENCHANT_CHANGED" then
        if GUF.Runtime.Binding("auras") then GUF.UpdateAuraEnchants() end
    elseif (event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE") and unit == "player" then
        -- Blizzard may have swapped the tokens before our handler runs.
        -- Resolve both again on the coalesced dispatch after its handlers.
        identity(player)
        identity(pet)
        queue(player, "cast")
        queue(pet, "cast")
        queue(target, "resources")
        GUF.QueueRecovery("vehicle-changed")
    elseif event == "UPDATE_SHAPESHIFT_FORM" or event == "UNIT_DISPLAYPOWER"
        or event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE"
        or event == "UNIT_POWER_BAR_SHOW" or event == "UNIT_POWER_BAR_HIDE" then
        if event == "UPDATE_SHAPESHIFT_FORM" then entry = player end
        queue(entry, "all")
        queue(entry, "resources")
        if entry == player or unit == "vehicle" then
            queue(target, "resources")
        end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        if event == "PLAYER_REGEN_DISABLED" then GUF.SetMovers(false)
        else
            if GUF.pending or GUF.updateQueued or not GUF.Runtime.lastSettings then
                GUF.RequestApply(nil, nil, "combat-ended")
            end
            GUF.Updates.Wake(true)
            for _, owner in pairs(GUF.frames) do
                local art = owner.artisticLayout
                if art and art.active and art.wantModel and not art.modelAccepted then queue(owner, "portrait") end
                if owner.predictions and owner.predictions.masksPending then queue(owner, "prediction") end
            end
        end
        GUF.UpdateConfigurationButton()
        GUF.UpdateFading(0)
        groupState()
        targetThreat()
    elseif event == "PLAYER_ENTERING_WORLD" then
        if GUF.auraPreviewUnit then GUF.SetConfigurationMode(false) end
        GUF.RefreshClassOptions()
        GUF.ResetTargetResources()
        GUF.RequestApply(nil, nil, "entering-world")
        GUF.Updates.Wake(true)
    elseif event == "PLAYER_UPDATE_RESTING" then
        queue(player, "indicators")
        queue(pet, "indicators")
    elseif groupEvents[event] then
        groupState()
        if event == "GROUP_ROSTER_UPDATE" then
            GUF.QueueBlizzardFrameRefresh()
            queue(target, "colors")
            targetThreat()
        end
    elseif event == "ARENA_OPPONENT_UPDATE" or event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS" then
        GUF.QueueBlizzardFrameRefresh()
    elseif event == "PLAYER_FLAGS_CHANGED" and unit then
        if entry then queue(entry, "all") end
    elseif event == "PLAYER_FLAGS_CHANGED" or event == "PLAYER_LEVEL_UP" or event == "PLAYER_GUILD_UPDATE"
        or event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        queue(player, "all")
        queue(target, "all")
        targetThreat()
    elseif entry then
        -- Identity, classification, connection, flags and level affect the
        -- name, text tags, status indicators and colors of this unit only.
        queue(entry, "all")
        if event == "UNIT_FACTION" then queue(entry, "auraFilters") end
        if event == "UNIT_NAME_UPDATE" or event == "UNIT_CLASSIFICATION_CHANGED" or event == "UNIT_CONNECTION" then
            queue(entry, "portrait")
            queue(entry, "resources")
        end
        if entry == target or event == "UNIT_FLAGS" then targetThreat() end
    end
    if entry and (event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_POWER_UPDATE"
        or event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER") then
        local counts = GUF.Updates.stats.values
        counts[entry.unit] = (counts[entry.unit] or 0) + 1
    end
end
