local addonName, GUF = ...

-- Session-only aggregates. Never retain event arguments, unit identities,
-- errors, rendered values or samples per frame. No timer or saved toggle.
local capture
local function memory()
    if GUF.Restricted() or GUF.editing then return end
    local refresh = C_AddOns and C_AddOns.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage
    local read = C_AddOns and C_AddOns.GetAddOnMemoryUsage or GetAddOnMemoryUsage
    if not refresh or not read or not pcall(refresh) then return end
    local ok, kb = pcall(read, addonName)
    if ok and not GUF.Secret(kb) and type(kb) == "number" then return math.floor(kb) end
end

local function snapshot()
    local stats = GUF.Updates.stats
    return { time = GetTime(), kb = memory(), frames = stats.framesCreated or 0,
        full = stats.full, targeted = stats.targeted, properties = GUF.NativeProperties.Count() }
end

local function count(key, amount)
    local counts = capture.counts
    counts[key] = (counts[key] or 0) + (amount or 1)
end

local function accumulate(map, key, elapsed)
    local bucket = map[key]
    if not bucket then
        bucket = { n = 0, total = 0, peak = 0 }
        map[key] = bucket
    end
    bucket.n, bucket.total = bucket.n + 1, bucket.total + elapsed
    bucket.peak = math.max(bucket.peak, elapsed)
end

local function finish(key, start, hook)
    if not start then return end
    local elapsed = debugprofilestop() - start
    if elapsed < 0 then return end
    accumulate(capture.timings, key, elapsed)
    if hook then accumulate(capture.hooks, hook, elapsed) end
end

local function keys(map)
    local names = {}
    for name in pairs(map) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function GUF.PerformanceCommand(action)
    if action == "start" then
        capture = { counts = {}, timings = {}, hooks = {}, initial = snapshot(), count = count, finish = finish }
        GUF.performance = capture
        GUF.Print("Recording started. Use /guf perf stop before reloading.")
        return
    elseif action == "reset" then
        GUF.performance, capture = nil, nil
        GUF.Print("Performance recording cleared.")
        return
    elseif action ~= "report" and action ~= "stop" and action ~= "" then
        GUF.Print("/guf perf start | stop | report | reset")
        return
    elseif not capture then
        GUF.Print("No recording in this session. Use /guf perf start. Reloading clears it.")
        return
    end
    if action == "stop" and GUF.performance then
        capture.final = snapshot()
        GUF.performance = nil
    end
    local first, last = capture.initial, capture.final or snapshot()
    local status = string.format("%s, %.1f s, %s", capture.final and "Stopped" or "Recording",
        last.time - first.time, GUF.isForever and "Forever" or "Retail")
    local applies = "Full applies " .. (last.full - first.full) .. ", targeted " .. (last.targeted - first.targeted)
    GUF.Print(status .. ". " .. applies .. ", resource reads " .. (capture.counts["resource reads"] or 0)
        .. ", segment writes " .. (capture.counts["segment writes"] or 0) .. ".")
    if GUF.Restricted() or GUF.editing then
        GUF.Print("Use /guf perf report outside combat and Edit Mode.")
        return
    end
    local lines = {
        status, applies,
        "Runtime frames " .. first.frames .. " -> " .. last.frames .. ", tracked properties "
            .. first.properties .. " -> " .. last.properties,
        "Addon KB " .. (first.kb or "n/a") .. " -> " .. (last.kb or "n/a"),
        "Inclusive timings in ms (nested calls overlap)"
    }
    local function timing(name, bucket)
        lines[#lines + 1] = string.format("%s x%d, total %.2f, peak %.2f", name, bucket.n, bucket.total, bucket.peak)
    end
    for _, name in ipairs(keys(capture.timings)) do timing(name, capture.timings[name]) end
    local hooks = keys(capture.hooks)
    if #hooks > 0 then
        table.sort(hooks, function(a, b) return capture.hooks[a].total > capture.hooks[b].total end)
        lines[#lines + 1] = "Top native hooks by total ms (included above)"
        for i = 1, math.min(8, #hooks) do timing(hooks[i], capture.hooks[hooks[i]]) end
    end
    lines[#lines + 1] = "Events and operations"
    for _, name in ipairs(keys(capture.counts)) do lines[#lines + 1] = name .. " " .. capture.counts[name] end
    local ok, result = pcall(GUF.ShowDiagnosticReport, "Good Unit Frames Performance", table.concat(lines, "\n"))
    if not ok or GUF.Secret(result) or not result then
        local detail = not ok and not GUF.Secret(result) and type(result) == "string" and result:sub(1, 180)
        GUF.Print("Report window unavailable. Showing results in local chat." .. (detail and " " .. detail or ""))
        for i = 3, #lines do GUF.Print(lines[i]) end
    end
end
