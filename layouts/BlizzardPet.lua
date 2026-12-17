local _, GUF = ...
local unpack = unpack or table.unpack

-- Reuse the same captured Player chrome/anchors as the Blizzard specimen.
-- Only our owned regions receive Pet values; PetFrame keeps secure interaction
-- and Blizzard's visibility, casting and unit controllers.
local function number(value)
    return not GUF.Secret(value) and type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function dimensions()
    local player = GUF.frames.player
    local original = player and player.original
    local width, height = original and original.width, original and original.height
    if number(width) and number(height) and width > 0 and height > 0 then return width, height end
end
GUF.BlizzardPetDimensions = dimensions

local function create(entry)
    local state = entry.petBlizzard
    if state and state.created then return state end
    state = { hidden = {}, renderBars = {}, textAreas = {} }
    entry.petBlizzard = state
    local view = GUF.Runtime.CreateFrame("Frame", nil, entry.frame)
    state.view = view
    view:EnableMouse(false); view:SetPoint("TOPLEFT"); view:Hide()
    view:SetFrameLevel(entry.frame:GetFrameLevel() + 6)
    state.name = GUF.Runtime.TrackRegion(view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    state.name:SetWordWrap(false); state.name:SetNonSpaceWrap(false); state.name:SetMaxLines(1)
    for _, kind in ipairs({ "health", "power" }) do
        local bar = GUF.Runtime.CreateFrame("StatusBar", nil, view)
        bar:EnableMouse(false)
        state.renderBars[kind] = bar
        local area = GUF.Runtime.CreateFrame("Frame", nil, view)
        area:SetFrameLevel(view:GetFrameLevel() + 22)
        area:SetAllPoints(bar)
        state.textAreas[kind] = area
    end
    state.primitives = { frame = view, unit = "pet", name = state.name,
        health = state.renderBars.health, power = state.renderBars.power }
    state.created = true
    GUF.Runtime.Constructed()
    return state
end

function GUF.SuppressBlizzardPetNative(entry)
    local state = entry.petBlizzard
    if not state or not state.active or state.writing then return end
    state.writing = true
    local cast = GUF.Client.ResolveCastBar("pet", entry.frame)
    local function collect(owner)
        if not owner or owner.goodUnitFramesOwned or owner == cast
            or GUF.IsOtherUnitFrame(owner, entry.frame) then return end
        local forbidden = owner.IsForbidden and owner:IsForbidden()
        if GUF.Secret(forbidden) or forbidden then return end
        local name = owner.GetName and owner:GetName() or ""
        if owner ~= entry.frame and (owner:GetObjectType() == "AuraContainer"
            or owner.GetAuraContainer or name:find("Buff", 1, true) or name:find("Debuff", 1, true)) then return end
        if owner.GetRegions then
            for _, region in pairs({ owner:GetRegions() }) do
                local kind = region:GetObjectType()
                if not region.goodUnitFramesOwned and (kind == "Texture" or kind == "FontString") then
                    state.hidden[region] = true
                    GUF.RegionAlpha(region, 0, false, "BlizzardPet")
                end
            end
        end
        if owner.GetChildren then for _, child in pairs({ owner:GetChildren() }) do collect(child) end end
    end
    collect(entry.frame)
    state.writing = nil
end

function GUF.SyncBlizzardPetBar(entry, kind)
    local state = entry.petBlizzard
    if not state or not state.active or state.renderWriting then return end
    state.renderWriting = true
    local cfg = GUF.Runtime.Settings("colors", entry).frames.pet
    local unit = entry.frame.unit or "pet"
    local value, maximum, powerType = GUF.ReadBarAmounts(unit, kind)
    local r, g, b = GUF.RenderedBarColor(entry, unit, kind, cfg, true)
    local bar = state.renderBars[kind]
    bar:SetMinMaxValues(0, maximum); bar:SetValue(value)
    bar:GetStatusBarTexture():SetDesaturated(true)
    GUF.TintPresentationBar(bar, r, g, b)
    state.renderWriting = nil
    return value, maximum, powerType
end

function GUF.RefreshBlizzardPetName(entry, valueOnly)
    local state = entry.petBlizzard
    if not state or not state.active or not state.presentation then return end
    local cfg = GUF.Runtime.Settings("text", entry).frames.pet
    local name = state.name
    local player = GUF.frames.player
    if not player or not player.name then return end
    if not valueOnly then
        state.presentation.position(player.name, name)
        GUF.StylePresentationText(name, cfg, cfg.text.name, GUF.PresentationTextSize(cfg, "name", "blizzard"))
        name:SetJustifyH(cfg.text.name.align)
        local points = GUF.ReadPoints(name)
        if points then
            name:ClearAllPoints()
            for _, point in ipairs(points) do
                name:SetPoint(point[1], point[2], point[3], point[4] + cfg.text.name.x, point[5] + cfg.text.name.y)
            end
        end
    end
    name:SetText(GUF.Client.UnitDisplayName(entry.frame.unit or "pet"))
    local r, g, b
    if cfg.nameColor == "custom" then r, g, b = unpack(cfg.customName)
    elseif cfg.nameColor == "class" then r, g, b = GUF.ClassColor("player")
    else r, g, b = GUF.ReactionNameColor(entry.frame.unit or "pet") end
    name:SetTextColor(r, g, b); name:SetShown(not cfg.hide.name)
end

function GUF.UpdateBlizzardPetState(entry, indicatorsOnly, refreshPortrait)
    local state = entry.petBlizzard
    if not state or not state.active or not state.presentation then return end
    if not indicatorsOnly then
        GUF.SuppressBlizzardPetNative(entry)
        GUF.SyncBlizzardPetBar(entry, "health"); GUF.SyncBlizzardPetBar(entry, "power")
    end
    GUF.RefreshBlizzardPetName(entry, indicatorsOnly)
    local unit, presentation = entry.frame.unit or "pet", state.presentation
    if refreshPortrait ~= false and presentation.portrait then GUF.SetArtisticPortraitTexture(presentation.portrait, unit) end
    local cfg = GUF.Runtime.Settings("text", entry).frames.pet
    for _, level in ipairs(presentation.levels) do
        if not indicatorsOnly then GUF.StylePresentationText(level, cfg, cfg.text.level, GUF.PresentationTextSize(cfg, "level", "blizzard")) end
        level:SetText(UnitLevel(unit))
    end
    local fighting = UnitAffectingCombat(unit)
    local sources = GUF.AutomaticIndicatorSources(entry)
    for kind, indicator in pairs(presentation.indicators or {}) do
        local source = sources[kind]
        local shown = false
        if kind == "combat" then shown = not GUF.Secret(fighting) and fighting == true
        elseif kind == "resting" then
            local resting = IsResting and IsResting()
            shown = not GUF.Secret(fighting) and not fighting and not GUF.Secret(resting) and resting == true
        elseif source then
            local visible = source:IsShown()
            shown = not GUF.Secret(visible) and visible == true
        elseif kind == "pvp" or kind == "pvpBackground" then
            local flagged = UnitIsPVP(unit)
            shown = not GUF.Secret(flagged) and flagged == true
        end
        indicator.frame:SetShown(shown and not cfg.hide[kind])
    end
end

function GUF.ApplyBlizzardPet(entry)
    if GUF.Restricted() or GUF.editing then return "deferred", "restricted" end
    local width, height = dimensions()
    if not width or not GUF.ReadPoints(entry.frame) then return "deferred", "native-geometry" end
    local state = create(entry)
    local ok, presentation = pcall(GUF.BuildBlizzardPresentation, entry.frame, state.presentation, "player", state.primitives, true)
    if not ok then
        -- A failed chrome build can have allocated child copies. Retire its
        -- owned root so a retry cannot expose a partial duplicate presentation.
        state.view:Hide(); state.created = nil
        error(presentation, 0)
    end
    state.presentation = presentation
    if not state.presentation or not state.presentation.health or not state.presentation.power then
        return "unavailable", "player-presentation"
    end
    state.active, state.rootOwned, state.width, state.height = true, true, width, height
    entry.layoutWriting, GUF.geometryWriting = true, true
    entry.frame:SetSize(width, height)
    entry.layoutWriting, GUF.geometryWriting = nil, nil
    state.textOwned = true
    for _, kind in ipairs({ "health", "power" }) do
        entry[kind .. "Text"]:SetParent(state.textAreas[kind])
        for _, text in pairs(entry[kind .. "Slots"] or {}) do text:SetParent(state.textAreas[kind]) end
    end
    GUF.UpdateBlizzardPetState(entry)
    state.view:Show()
    return "applied"
end

function GUF.ReleaseBlizzardPet(entry)
    local state = entry.petBlizzard
    if not state or not (state.active or state.rootOwned or state.textOwned or next(state.hidden)) then return "released" end
    if GUF.Restricted() or GUF.editing then return "deferred", "restricted" end
    state.active = false; state.view:Hide()
    if state.textOwned then
        for _, kind in ipairs({ "health", "power" }) do
            entry[kind .. "Text"]:Hide(); entry[kind .. "Text"]:SetParent(entry[kind])
            for _, text in pairs(entry[kind .. "Slots"] or {}) do text:Hide(); text:SetParent(entry[kind]) end
        end
        state.textOwned = nil
    end
    for region in pairs(state.hidden) do
        if GUF.RegionAlpha(region, nil, false, "BlizzardPet") then state.hidden[region] = nil end
    end
    if state.rootOwned then
        local width, height = entry.original.width, entry.original.height
        if not number(width) or not number(height) or not GUF.ReadPoints(entry.frame) then return "deferred", "native-geometry" end
        entry.layoutWriting, GUF.geometryWriting = true, true
        entry.frame:SetSize(width, height)
        entry.layoutWriting, GUF.geometryWriting = nil, nil
        state.rootOwned = nil
    end
    if next(state.hidden) then return "deferred", "native-artwork" end
    return "released"
end

function GUF.RefreshBlizzardPetGeometry(entry, region)
    local state = entry.petBlizzard
    if state and state.active and region == entry.frame then
        if GUF.Restricted() or GUF.editing then return false, true end
        entry.layoutWriting, GUF.geometryWriting = true, true
        region:SetSize(state.width, state.height)
        entry.layoutWriting, GUF.geometryWriting = nil, nil
        return true
    end
end

function GUF.BlizzardPetRole(entry, role)
    local state = entry.petBlizzard
    local active = state and state.active
    if role == "ownedBars" then return active or false end
    if role == "root" or role == "auraTop" or role == "auraBottom" then return entry.frame end
    if role == "health" or role == "power" then return active and state.renderBars[role] or entry[role] end
    if role == "healthText" or role == "powerText" or role == "healthAnchor" or role == "powerAnchor" then
        local kind = role:find("health", 1, true) and "health" or "power"
        return active and state.textAreas[kind] or entry[kind]
    end
    if role == "name" then return active and state.presentation.nameArea or entry.health end
    if role == "portrait" then return active and state.presentation.portrait or entry.portrait end
    if role == "cast" then return GUF.NativeCastBar(entry) end
    if role == "castAnchor" then return active and state.renderBars.power or entry.power end
end
