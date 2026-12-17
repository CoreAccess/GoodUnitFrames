local _, GUF = ...

-- Player/Target retain native presentation; Pet uses the same captured chrome
-- on its own secure button through an owned, independently bound view.

GUF.Layouts.Register({
    id = "blizzard", title = "Blizzard", order = 10,
    description = "Default blizzard frames with simple modifications",
    units = { player = true, target = true, pet = true },
    defaults = GUF.factoryLayoutDefaults.blizzard,
    allowSize = false,
    scale = { minimum = 1, maximum = 1.5, step = .01, nativeSetting = true },
    capabilities = function(unit)
        return { artwork = false, design = false, barGeometry = false,
            levelIndicator = false, classResources = false,
            roleIndicator = unit == "player", raid = false, classification = false,
            threatRotation = false, bossAuras = unit == "player",
            levelText = GUF.IsManagedUnit(unit), threat = false }
    end,
    renderCard = function(parent, entry)
        return GUF.OptionsUI.BlizzardLayoutCard(parent, entry)
    end,
    presentation = {
        nativeBarColors = true,
        dimensions = function(unit) if unit == "pet" then return GUF.BlizzardPetDimensions() end end,
        syncBar = function(entry, kind) if entry.unit == "pet" then return GUF.SyncBlizzardPetBar(entry, kind) end end,
        suppressBars = function(entry) if entry.unit == "pet" then return GUF.SuppressBlizzardPetNative(entry) end end,
        refreshText = function(entry) if entry.unit == "pet" then return GUF.RefreshBlizzardPetName(entry) end end,
        createSample = function(unit, parent) return GUF.CreateBlizzardSpecimen(unit, parent) end,
        renderSample = function(entry, scenario, context) return GUF.RenderBlizzardSample(entry, scenario, context) end,
        geometry = function(context) return GUF.BlizzardPresentationGeometry(context) end,
        role = function(entry, role) return GUF.BlizzardPresentationRole(entry, role) end,
        bounds = function(context) return GUF.Presentation.LayoutBounds(context) end,
    },
    live = {
        release = function(entry)
            if entry.unit == "pet" then return GUF.ReleaseBlizzardPet(entry) end
            return GUF.ReleaseBlizzardPlayerRole(entry)
        end,
        apply = function(entry)
            if entry.unit == "pet" then return GUF.ApplyBlizzardPet(entry) end
            return "applied"
        end,
        finalize = function(entry) if entry.unit == "pet" then GUF.UpdateBlizzardPetState(entry) end end,
        writerStates = function(entry) return entry.petBlizzard and { entry.petBlizzard } or {} end,
        recover = function(entry) if entry.unit == "pet" then return GUF.ReleaseBlizzardPet(entry) end end,
        pending = function(entry)
            local state = entry.petBlizzard
            return state and not state.active and (state.rootOwned or next(state.hidden))
        end,
        cleanupReady = function() return not GUF.Restricted() and not GUF.editing end,
        refreshGeometry = function(entry, region)
            if entry.unit == "pet" then return GUF.RefreshBlizzardPetGeometry(entry, region) end
        end,
    },
})
