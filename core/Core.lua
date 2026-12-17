local addonName, GUF = ...
-- Shared addon setup and coordination.
local events = CreateFrame("Frame")
local resourceRecoverySources = { PLAYER_SPECIALIZATION_CHANGED = "specialization-changed",
    PLAYER_TALENT_UPDATE = "talents-changed", TRAIT_CONFIG_UPDATED = "traits-changed" }

local function performanceSlash(message)
    if not GUF.PerformanceCommand then
        GUF.Print("Performance module missing. Restart WoW so it loads the current addon files.")
        return
    end
    local action = (message or ""):lower():match("^%s*(.-)%s*$")
    local ok, err = pcall(GUF.PerformanceCommand, action)
    if not ok then
        local detail = not GUF.Secret(err) and type(err) == "string" and err:sub(1, 200) or "Unknown error"
        GUF.Print("Performance command failed. " .. detail)
    end
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if GUF.performance then GUF.performance.count(event) end
    if event == "ADDON_LOADED" then
        if arg1 == addonName then GUF.InitializeDB() end
        if GUF.db then
            GUF.InvalidateResourceHosts()
            GUF.WatchRetailResourceLifecycle()
            GUF.QueueBlizzardFrameRefresh()
            -- Reconcile late native aura support through the normal guarded
            -- apply tick; never recurse into layout during LoadAddOn callbacks.
            if GUF.Client.IsAuraContainerAddon(arg1) then GUF.QueueRecovery("aura-addon") end
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        if not GUF.db then GUF.InitializeDB() end
        GUF.loggedIn = true
        GUF.WatchRetailResourceLifecycle()
        GUF.RequestApply(nil, nil, "login")
        GUF.RegisterUnitEvents(events)
        if EventRegistry then
            EventRegistry:RegisterCallback("EditMode.Enter", GUF.BeginEditMode, GUF)
            EventRegistry:RegisterCallback("EditMode.SavedLayouts", GUF.SaveEditModePositions, GUF)
            EventRegistry:RegisterCallback("EditMode.Exit", GUF.EndEditMode, GUF)
        end
        SLASH_GUF1 = "/guf"
        SLASH_GUF2 = "/goodunitframes"
        SLASH_GOODDIVIDER1 = "/gufdivider"
        SlashCmdList.GOODDIVIDER = function() GUF.ShowTargetDividerReport() end
        SLASH_GOODRESOURCES1 = "/gufresources"
        SlashCmdList.GOODRESOURCES = function() GUF.ShowResourceReport() end
        SLASH_GOODPERF1 = "/gufperf"
        SlashCmdList.GOODPERF = performanceSlash
        SlashCmdList.GUF = function(message)
            local command = (message or ""):lower():match("^%s*(.-)%s*$")
            if command == "perf" or command:match("^perf%s") then performanceSlash(command:sub(5))
            elseif command == "unlock" then GUF.SetMovers(true)
            elseif command == "lock" then GUF.SetMovers(false)
            elseif command == "reset" then
                if GUF.ResetCurrentProfile() then GUF.Print("Current " .. GUF.title .. " profile reset.") end
            elseif command == "status" then
                GUF.Print("v" .. GUF.version .. "; options: /guf"
                    .. "; pending changes: " .. ((GUF.pending or GUF.updateQueued) and "yes" or "no")
                    .. "; aura error: " .. (GUF.auraError or "none"))
            elseif command == "targetdebug" then GUF.PrintArtisticTargetBars()
            elseif command == "portraitdebug" then GUF.PrintPortraitArtworkStatus()
            elseif command == "dividerdebug" then GUF.ShowTargetDividerReport()
            elseif command == "resourcesdebug" then GUF.ShowResourceReport()
            elseif command == "layoutdebug" then GUF.ShowLayoutReport()
            elseif command == "updatedebug" then GUF.ShowUpdateReport()
            elseif command == "previewdebug" then
                if GUF.UnitLayout(GUF.options and GUF.options.unit) == "flat" then GUF.ShowFlatPreviewReport()
                else GUF.ShowBlizzardPreviewReport() end
            elseif command == "" or GUF.IsManagedUnit(command) then GUF.OpenOptions(GUF.IsManagedUnit(command) and command or nil)
            else GUF.Print("/guf [player|target|pet|unlock|lock|reset|status]") end
        end
        return
    end
    if not GUF.db or not GUF.loggedIn then return end
    if event == "SPELLS_CHANGED" then
        -- Spellbook refreshes can occur with no layout or spec change.
        -- Re-evaluate public spell-dependent limits without retiring rows.
        GUF.QueueUnitRefresh(GUF.frames.player, "resources")
        GUF.QueueUnitRefresh(GUF.frames.target, "resources")
        return
    elseif resourceRecoverySources[event] then
        if event == "PLAYER_SPECIALIZATION_CHANGED" and not GUF.Secret(arg1) and arg1 and arg1 ~= "player" then
            if arg1 == "target" and GUF.frames.target then
                GUF.ResetTargetResources()
                GUF.QueueUnitRefresh(GUF.frames.target, "resources")
            end
            return
        end
        GUF.RefreshClassOptions()
        if GUF.isRetail then
            GUF.ResetRetailResourceCaches()
            GUF.InvalidateResourceHosts()
            GUF.resourceOptionsPending = true
        end
        GUF.QueueRecovery(resourceRecoverySources[event])
        GUF.Updates.Wake(true)
        return
    elseif event == "INSPECT_READY" then
        GUF.ResetTargetResources()
        GUF.QueueUnitRefresh(GUF.frames.target, "resources")
        return
    end
    GUF.HandleUnitEvent(event, arg1, arg2)
end)
