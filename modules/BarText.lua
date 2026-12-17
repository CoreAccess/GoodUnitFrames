local _, GUF = ...

local function leaseAlpha(region, value, relative)
    return GUF.RegionAlpha(region, value, relative, "BarText")
end
local unpack = unpack or table.unpack

GUF.textModes = { { "blizzard", "Blizzard" }, { "current", "Current" }, { "maximum", "Maximum" },
    { "currentmax", "Current / maximum" }, { "percent", "Percentage" }, { "currentpercent", "Current + percentage" },
    { "deficit", "Missing amount" }, { "none", "Hidden" } }

local function missingAmount(unit, kind, powerType, value, maximum)
    local api
    if kind == "health" then api = UnitHealthMissing else api = UnitPowerMissing end
    if api then
        local ok, result
        if kind == "health" then ok, result = pcall(api, unit, true)
        else ok, result = pcall(api, unit, powerType, false) end
        if ok then return result end
    end
    if not GUF.Secret(value) and not GUF.Secret(maximum)
        and type(value) == "number" and type(maximum) == "number" then return maximum - value end
end

local function format(text, mode, value, maximum, percent, abbreviate, missing)
    local function number(value)
        if abbreviate and AbbreviateNumbers then return AbbreviateNumbers(value) end
        return value
    end
    if mode == "none" or mode == "blizzard" then text:Hide(); return end
    text:Show()
    if mode == "current" then text:SetText(number(value))
    elseif mode == "maximum" then text:SetText(number(maximum))
    elseif mode == "currentmax" then text:SetFormattedText("%s / %s", number(value), number(maximum))
    elseif mode == "deficit" then
        if GUF.Secret(missing) or missing ~= nil then text:SetFormattedText("-%s", number(missing))
        elseif not GUF.Secret(value) and not GUF.Secret(maximum) then text:SetFormattedText("-%s", number(maximum - value))
        else text:SetText(number(value)) end
    elseif not GUF.Secret(percent) and percent == nil then text:SetText(number(value))
    elseif mode == "currentpercent" then text:SetFormattedText("%s (%.0f%%)", number(value), percent)
    else text:SetFormattedText("%.0f%%", percent) end
end

local function centeredStatusText(entry, kind, anchor, status, layout)
    local cfg = GUF.TextFrameSettings(entry)
    local options, text = cfg.text[kind], entry[kind .. "Text"]
    if layout and entry.configurationPreview then
        GUF.StylePresentationText(text, cfg, options)
        text:SetTextColor(unpack(options.color))
    elseif layout then GUF.StyleText(entry, text, kind, true) end
    if layout then
        -- Public saved font size and natural width avoid reading native bar bounds.
        text:ClearAllPoints(); text:SetPoint("CENTER", anchor, "CENTER")
        text:SetSize(0, (options.custom and options.size or cfg.fontSize) + 4)
        text:SetJustifyH("CENTER"); text:SetJustifyV("MIDDLE")
        text:SetWordWrap(false)
    end
    if status then text:SetText(status); text:Show() else text:Hide() end
end

local function restrictedFieldFallback(entry, kind, options, data)
    local owned = entry[kind .. "Text"]
    local slots = entry[kind .. "Slots"]
    if slots then for _, text in pairs(slots) do text:Hide() end end

    -- The three positioned fields are structural and may need to wait for
    -- combat to end. Keep one useful configured value in the FontString that
    -- already exists on the bar, so a restricted first apply is not blank.
    local active = false
    for _, side in ipairs({ "center", "left", "right" }) do
        local field = options.fields and options.fields[side]
        if GUF.BarFieldActive(field) then
            if field.parts then active = GUF.SetBarContent(owned, field.parts, data, field)
            elseif field.expression then
                GUF.SetTaggedText(owned, field.expression, data, field.abbreviate)
                active = true
            end
            if active then break end
        end
    end
    owned:SetShown(active)
    entry[kind .. "FieldFallback"] = active or nil
    for _, text in pairs(GUF.NativeTexts(entry, kind)) do leaseAlpha(text, active and 0 or nil) end
    return active
end
local function releaseNativeFields(entry, kind)
    if not entry[kind .. "FieldFallback"] then return end
    entry[kind .. "FieldFallback"] = nil
    for _, text in pairs(GUF.NativeTexts(entry, kind)) do leaseAlpha(text, nil) end
end

local function hideOwnedOutputs(entry, kind, owned, anchor, layout, options)
    if layout and options.fieldLayout then
        GUF.RenderBarFields(entry, kind, nil, anchor, true)
    end
    if entry[kind .. "Slots"] then for _, text in pairs(entry[kind .. "Slots"]) do text:Hide() end end
    owned:Hide()
end

local function percentage(unit, current, max, callback, resource, powerType)
    local scale = CurveConstants and CurveConstants.ScaleTo100
    if callback and scale then
        if resource then
            local resourceType = powerType
            if not GUF.Secret(resourceType) and resourceType == nil then resourceType = UnitPowerType(unit) end
            return callback(unit, resourceType, false, scale)
        end
        return callback(unit, false, scale)
    end
    if not GUF.Secret(current) and not GUF.Secret(max) and type(current) == "number"
        and type(max) == "number" and max > 0 then return current / max * 100 end
end

function GUF.UpdateBarText(entry, kind, layout, textOnly)
    layout = not not layout
    local bar, cfg = entry[kind], GUF.Runtime.Settings("text", entry).frames[entry.unit]
    local owned = entry[kind .. "Text"]
    if not bar or not owned then return end
    local value, maximum, powerType
    if not textOnly then value, maximum, powerType = GUF.SyncRenderedBar(entry, kind) end
    local anchor = GUF.Presentation.Role(entry, kind .. "Anchor") or bar
    local options = cfg.text[kind]
    if layout and options.fieldLayout then
        -- Pre-position the status/fallback label before combat too.
        centeredStatusText(entry, kind, anchor, nil, true)
    end
    local exists = UnitExists(entry.frame.unit or entry.unit)
    if not GUF.Secret(exists) and not exists then
        hideOwnedOutputs(entry, kind, owned, anchor, layout, options)
        if kind == "health" and entry.healthStatusText then
            entry.healthStatusText = nil
            for _, text in pairs(GUF.NativeTexts(entry, kind)) do leaseAlpha(text, nil) end
            for _, text in pairs(GUF.NativeHealthStatusTexts(entry)) do leaseAlpha(text, nil) end
        end
        return true
    end
    if kind == "power" and GUF.Presentation.Role(entry, "powerAbsent") then
        hideOwnedOutputs(entry, kind, owned, anchor, layout, options)
        return true
    end
    local unit = entry.frame.unit or entry.unit
    local previousHealthStatus
    if kind == "health" then
        previousHealthStatus = entry.healthStatusText
        local status = GUF.UnitHealthStatus(unit)
        if status ~= previousHealthStatus then
            entry.healthStatusText = status
            for _, text in pairs(GUF.NativeTexts(entry, kind)) do leaseAlpha(text, status and 0 or nil) end
            -- Blizzard's separate Dead/Unconscious labels retain their native
            -- anchors. Only our centered label belongs over the custom fields.
            for _, text in pairs(GUF.NativeHealthStatusTexts(entry)) do leaseAlpha(text, status and 0 or nil) end
        end
        if status then
            hideOwnedOutputs(entry, kind, owned, anchor, layout, options)
            -- The owned text area follows the current Health host on both
            -- edges, so NPCs without Power center within expanded Health.
            centeredStatusText(entry, kind, anchor, status, not options.fieldLayout
                and (layout or (not previousHealthStatus and not GUF.Restricted())))
            return true
        end
        if previousHealthStatus and not options.fieldLayout and not GUF.Restricted() then layout = true end
    end
    -- Text-only refreshes and stock bars have no simultaneous owned fill.
    if not GUF.Secret(value) and value == nil then
        value, maximum, powerType = GUF.ReadBarAmounts(unit, kind)
    end
    if options.fieldLayout then
        local wanted = GUF.BarTextDependencies(entry, kind, options)
        local health, healthMax, power, powerMax
        if kind == "health" then
            health, healthMax = value, maximum
            if wanted.needsPower then
                power, powerMax, powerType = GUF.ReadBarAmounts(unit, "power")
            end
        else
            power, powerMax = value, maximum
            if wanted.needsHealth then health, healthMax = UnitHealth(unit), UnitHealthMax(unit) end
        end
        local healthPercent, powerPercent
        if wanted.healthPercent or wanted.perhp or (wanted.percent and kind == "health") then
            healthPercent = percentage(unit, health, healthMax, UnitHealthPercent)
        end
        if wanted.powerPercent or wanted.perpp or (wanted.percent and kind == "power") then
            powerPercent = percentage(unit, power, powerMax, UnitPowerPercent, true, powerType)
        end
        local level = wanted.level and UnitLevel(unit)
        if not GUF.Secret(level) and type(level) == "number" and level < 0 then level = "??" end
        local status = wanted.status and kind == "power" and GUF.UnitHealthStatus(unit) or ""
        local percent, name
        if kind == "health" then percent = healthPercent else percent = powerPercent end
        if wanted.name then
            if GUF.isForever then name = GUF.Client.UnitDisplayName(unit)
            elseif GetUnitName then name = GetUnitName(unit, true)
            else name = UnitName(unit) end
        end
        local data = GUF.ExtendBarTextData({ value = value, maximum = maximum,
            percent = percent,
            health = health, healthMax = healthMax, healthPercent = healthPercent,
            power = power, powerMax = powerMax, powerPercent = powerPercent,
            powerType = powerType, level = level, name = name, status = status }, unit, wanted, kind)
        if not layout and (not entry[kind .. "Slots"] or not entry[kind .. "Slots"].left
            or not entry[kind .. "Slots"].center or not entry[kind .. "Slots"].right) then
            GUF.DeferRuntime("text-fields")
            if not GUF.editing and GUF.Restricted() then
                return restrictedFieldFallback(entry, kind, options, data)
            end
            owned:Hide()
            releaseNativeFields(entry, kind)
            return false
        end
        -- The BarText alpha lease still owns duplicate native labels; the
        -- full configured fields take over from the temporary fallback.
        entry[kind .. "FieldFallback"] = nil
        local rendered = GUF.RenderBarFields(entry, kind, data, anchor, layout)
        if rendered then owned:Hide() end
        return not not rendered
    end
    releaseNativeFields(entry, kind)
    if not GUF.Secret(maximum) and (not maximum or maximum <= 0) then
        hideOwnedOutputs(entry, kind, owned, anchor, layout, options)
        return true
    end
    local full = options.hideFull and not GUF.Secret(value) and not GUF.Secret(maximum) and value == maximum
    if not options.split and cfg[kind .. "Text"] == "blizzard" and not (entry.petBlizzard and entry.petBlizzard.active) then
        hideOwnedOutputs(entry, kind, owned, anchor, layout, options)
        for _, text in pairs(GUF.NativeTexts(entry, kind)) do leaseAlpha(text, full and 0 or nil) end
        return true
    end
    if full then hideOwnedOutputs(entry, kind, owned, anchor, layout, options); return true end
    local percent
    local scale = CurveConstants and CurveConstants.ScaleTo100
    if kind == "health" and UnitHealthPercent and scale then percent = UnitHealthPercent(unit, false, scale)
    elseif kind == "power" and UnitPowerPercent and scale then percent = UnitPowerPercent(unit, powerType, false, scale)
    elseif not GUF.Secret(value) and not GUF.Secret(maximum) then percent = value / maximum * 100 end
    if options.split then
        local slots = GUF.PrepareBarFields(entry, kind, layout)
        if not slots then GUF.DeferRuntime("text-fields"); return false end
        owned:Hide()
        for _, text in pairs(slots) do text:Hide() end
        for _, side in ipairs({ "left", "center", "right" }) do
            local text = slots[side]
            if layout then
                GUF.StyleText(entry, text, kind, true)
                text:ClearAllPoints()
                local point = side == "center" and "CENTER" or side:upper()
                local inset = side == "left" and 4 or side == "right" and -4 or 0
                text:SetPoint(point, anchor, point, inset + options.x, options.y)
                text:SetJustifyH(point)
                text:SetWidth(0)
            end
            local missing = options[side] == "deficit" and missingAmount(unit, kind, powerType, value, maximum)
            format(text, options[side], value, maximum, percent, options.abbreviate, missing)
        end
    else
        if entry[kind .. "Slots"] then
            for _, text in pairs(entry[kind .. "Slots"]) do text:Hide() end
        end
        owned:Hide()
        if layout then
            GUF.StyleText(entry, owned, kind, true)
            owned:ClearAllPoints()
            owned:SetPoint("LEFT", anchor, "LEFT", 4 + options.x, options.y)
            owned:SetPoint("RIGHT", anchor, "RIGHT", -4 + options.x, options.y)
            owned:SetJustifyH(options.align)
        end
        local mode = cfg[kind .. "Text"]
        if mode == "blizzard" and entry.petBlizzard and entry.petBlizzard.active then mode = "currentmax" end
        local missing = mode == "deficit" and missingAmount(unit, kind, powerType, value, maximum)
        format(owned, mode, value, maximum, percent, options.abbreviate, missing)
    end
    return true
end

function GUF.RenderPreviewBarText(entry, kind, data, anchor)
    local cfg = GUF.TextFrameSettings(entry)
    local options = cfg.text[kind]
    local owned = entry[kind .. "Text"]
    owned:Hide()
    for _, text in pairs(entry[kind .. "Slots"]) do text:Hide() end
    -- Synthetic status replaces every field/format, even when all fields are
    -- disabled. Do not let saved alignment, offsets or hide-full move/hide it.
    if kind == "health" and data.status and data.status ~= "" then
        centeredStatusText(entry, kind, anchor, data.status, true)
        return
    end
    if options.fieldLayout then GUF.RenderBarFields(entry, kind, GUF.ExtendSampleTextData(data), anchor); return end
    if options.hideFull and data.value == data.maximum then return end
    local function layout(text, point, mode)
        text:ClearAllPoints()
        local inset = point == "LEFT" and 4 or point == "RIGHT" and -4 or 0
        text:SetPoint(point, anchor, point, inset + options.x, options.y)
        GUF.StylePresentationText(text, cfg, options)
        text:SetSize(options.split and 0 or math.max(1, anchor:GetWidth() - 8), anchor:GetHeight())
        text:SetJustifyH(options.split and point or options.align)
        text:SetTextColor(unpack(options.color))
        format(text, mode == "blizzard" and "currentmax" or mode, data.value, data.maximum, data.percent, options.abbreviate)
    end
    if options.split then
        for _, side in ipairs({ "left", "center", "right" }) do layout(entry[kind .. "Slots"][side], side == "center" and "CENTER" or side:upper(), options[side]) end
    else layout(owned, "CENTER", cfg[kind .. "Text"]) end
end
