local _, GUF = ...
local UI = GUF.OptionsUI

UI.RegisterPage("frame", "Frame", function(builder, unit)
    if unit == "pet" then
        builder.Group()
        local host = builder.Row("Style")
        local choices = {}
        for _, layout in ipairs(GUF.Layouts.List()) do
            if GUF.Layouts.IsAvailable(layout.id, "pet") then choices[#choices + 1] = { layout.id, layout.title } end
        end
        host.petStyle = UI.Dropdown(host, choices, function()
            local request = GUF.petLayoutRequest
            return request and request.profile == GUF.db and request.style or GUF.UnitLayout("pet")
        end, GUF.SelectPetLayout, host.petStyle)
        host.petStyle:ClearAllPoints()
        host.petStyle:SetPoint("LEFT", 160, 0)
        host.petStyle:SetPoint("RIGHT", -5, 0)
        UI.Tooltip(host.petStyle, "Pet style", "Choose Blizzard, Artistic or Flat for the Pet frame. Each style remembers its own Pet settings. Changes apply after combat or Edit Mode ends.")
    end
    UI.BuildFrameSize(builder, unit)
    if UI.LayoutCapabilities(unit).flat then
        builder.Group("Size")
        builder.Slider("Frame width", 120, 800, 1, false, "bars", "width")
        builder.Slider("Health height", 10, 160, 1, false, "bars", "healthSize", "height")
        builder.Slider("Power height", 5, 80, 1, false, "bars", "powerSize", "height")
        builder.Group("Portrait")
        builder.Setting("flat.portrait")
        builder.Setting("flat.backgroundAlpha")
    end
    if UI.LayoutCapabilities(unit).artwork then
        builder.Group("Portrait Scale")
        local minimum, maximum = GUF.ArtisticPortraitScaleLimits(unit)
        builder.Slider("Portrait scale", minimum, maximum, .01, true, "artistic", "portraitScale")
        if UI.LayoutCapabilities(unit).classification then builder.Check("Show classification dragons", "artistic", "dragons") end
    end
    UI.BuildManualPosition(builder, unit)
end)
