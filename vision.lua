local mp = require "mp"
local input = require "mp.input"
local utils = require "mp.utils"

local overlay = mp.create_osd_overlay("ass-events")
local colors = {
    panel = "211B15",
    track = "575049",
    text = "F6F4EF",
    muted = "D1C5B7",
    accent = "AEE8BB",
}
local panel
local controls = false
local dialog = false
local notice
local notice_until = 0
local last_overlay

local shortcuts = {
    {"o / O", "Open / queue a path or URL"},
    {"l / t", "Choose a playlist item / track"},
    {"Space / s", "Play or pause / stop"},
    {"n / p", "Next / previous item"},
    {"Left / Right", "Seek 10 seconds / browse images"},
    {"Shift / Ctrl + Left or Right", "Seek 3 seconds / 1 minute"},
    {"Up / Down", "Volume / pan a zoomed image"},
    {"Ctrl + Up or Down / m", "Volume / mute"},
    {"Wheel up / down", "Volume"},
    {"+ / − / =", "Change or reset speed / image zoom"},
    {"f / r", "Fit or fill / rotate 90°"},
    {"e / E", "Frame forward / back"},
    {"v / j / b", "Toggle subtitles / cycle tracks"},
    {"V / B", "Load a subtitle or audio file"},
    {"g / S", "Jump to time / save a PNG"},
    {"i / Tab / Esc", "Media info / controls / dismiss"},
    {"? / q", "Shortcuts / quit"},
}

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function prop(name, fallback)
    return mp.get_property_native(name, fallback)
end

local function is_image()
    return prop("current-tracks/video/image", false)
        and not prop("current-tracks/video/albumart", false)
        and not prop("current-tracks/audio/id")
end

local function clock(seconds)
    if not seconds or seconds < 0 or seconds == math.huge then return "–:––" end
    local total = math.floor(seconds)
    local h, m, s = math.floor(total / 3600), math.floor(total / 60) % 60, total % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
    return ("%d:%02d"):format(m, s)
end

local function clean(value)
    return (tostring(value or ""):gsub("%c", " "))
end

local function fit_text(value, limit)
    value = clean(value)
    local count = 0
    for i in value:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1
        if count > limit then return value:sub(1, i - 1) .. "…" end
    end
    return value
end

local function text(x, y, align, size, color, value, bold)
    local tags = ("{\\an%d\\pos(%d,%d)\\q2\\fnSans\\fs%d\\bord0\\shad0\\c&H%s&%s}")
        :format(align, math.floor(x), math.floor(y), size, color, bold and "\\b1" or "")
    return tags .. mp.command_native({"escape-ass", clean(value)})
end

local function rectangle(x, y, w, h, color, alpha)
    return ("{\\an7\\pos(%d,%d)\\bord0\\shad0\\c&H%s&\\alpha&H%s&\\p1}m 0 0 l %d 0 %d %d 0 %d{\\p0}")
        :format(math.floor(x), math.floor(y), color, alpha or "00",
            math.floor(w), math.floor(w), math.floor(h), math.floor(h))
end

local function title()
    return prop("media-title", prop("filename", "Vision"))
end

local function media_info()
    local rows = {{"Title", title()}, {"Source", prop("path", "—")}}
    local video = prop("video-params")
    if video then
        local fps = prop("container-fps")
        local size = ("%d × %d"):format(video.w, video.h)
        rows[#rows + 1] = {"Video", size .. (fps and (" · %.2f fps"):format(fps) or "")}
    end
    local codec = prop("video-codec")
    if codec then rows[#rows + 1] = {"Video codec", codec} end
    local audio = prop("audio-params")
    if audio then
        rows[#rows + 1] = {"Audio", ("%s · %.1f kHz"):format(audio.channels, audio.samplerate / 1000)}
    end
    local audio_codec = prop("audio-codec-name")
    if audio_codec then rows[#rows + 1] = {"Audio codec", audio_codec} end
    local duration = prop("duration")
    if duration and not is_image() then rows[#rows + 1] = {"Duration", clock(duration)} end
    return rows
end

local function draw_list(data, width, header, rows)
    local w = math.min(width - 32, 680)
    local h = 84 + #rows * 27
    local x, y = (width - w) / 2, (720 - h) / 2
    local col = math.min(w * 0.48, 304)
    data[#data + 1] = rectangle(x, y, w, h, colors.panel, "08")
    data[#data + 1] = rectangle(x, y, w, 2, colors.accent)
    data[#data + 1] = text(x + 20, y + 19, 7, 25, colors.text, header, true)
    data[#data + 1] = text(x + w - 20, y + 26, 9, 14, colors.muted, "Esc  Close")
    for i, row in ipairs(rows) do
        local yy = y + 63 + (i - 1) * 27
        data[#data + 1] = text(x + 20, yy, 7, 15, colors.accent, fit_text(row[1], math.floor((col - 24) / 9)))
        data[#data + 1] = text(x + col, yy, 7, 17, colors.text, fit_text(row[2], math.floor((w - col - 16) / 9)))
    end
end

local function draw_controls(data, width, active_notice)
    local w = math.min(width - 32, 1000)
    local x = (width - w) / 2
    local captions = prop("current-tracks/sub/id") and prop("sub-visibility", true)
    local y = captions and 18 or 608
    local image = is_image()
    local duration = prop("duration")
    local elapsed = prop("time-pos", 0)
    local position = prop("playlist-pos-1", 0)
    local count = prop("playlist-count", 0)
    local status
    if image then
        status = count > 1 and ("%d / %d"):format(position, count) or "Image"
    else
        status = clock(elapsed) .. (duration and (" / " .. clock(duration)) or "")
    end

    data[#data + 1] = rectangle(x, y, w, 94, colors.panel, "10")
    data[#data + 1] = text(x + 16, y + 13, 7, 21, colors.text,
        fit_text(title(), math.floor((w - 168) / 11)), true)
    data[#data + 1] = text(x + w - 16, y + 17, 9, 16, colors.muted, status)
    if not image and duration and duration > 0 then
        local progress = clamp(elapsed / duration, 0, 1)
        data[#data + 1] = rectangle(x + 16, y + 46, w - 32, 4, colors.track)
        if progress > 0 then
            data[#data + 1] = rectangle(x + 16, y + 46, (w - 32) * progress, 4, colors.accent)
        end
    end
    local detail = "Playing"
    if image then
        detail = ("%.0f%% zoom"):format(100 * 2 ^ prop("video-zoom", 0))
    elseif prop("paused-for-cache", false) then
        detail = "Buffering"
    elseif prop("pause", false) then
        detail = "Paused"
    end
    data[#data + 1] = text(x + 16, y + 62, 7, 17, colors.accent,
        fit_text(active_notice or detail, math.floor((w - 200) / 10)))
    data[#data + 1] = text(x + w - 16, y + 62, 9, 16, colors.muted, "l  Playlist    ?  Shortcuts")
end

local function draw()
    local screen_width, screen_height = mp.get_osd_size()
    if not screen_width or not screen_height or screen_height < 1 or screen_width < 1 then return end
    local width = math.max(240, math.floor(screen_width * 720 / screen_height))
    local data = {}
    local active_notice = mp.get_time() < notice_until and notice or nil
    if not dialog then
        if panel == "help" then
            draw_list(data, width, "Shortcuts", shortcuts)
        elseif panel == "info" then
            draw_list(data, width, "Media information", media_info())
        elseif prop("idle-active", true) then
            data[#data + 1] = text(width / 2, 296, 8, 48, colors.text, "vision", true)
            data[#data + 1] = text(width / 2, 365, 8, 18, colors.accent, "o  Open media      l  Playlist")
            data[#data + 1] = text(width / 2, 398, 8, 16, colors.muted, "?  Shortcuts      q  Quit")
            if active_notice then
                data[#data + 1] = text(width / 2, 446, 8, 17, colors.text,
                    fit_text(active_notice, math.floor((width - 32) / 9)))
            end
        elseif controls or active_notice then
            draw_controls(data, width, active_notice)
        end
    end
    local output = table.concat(data, "\n")
    if output == last_overlay and overlay.res_x == width then return end
    last_overlay = output
    overlay.res_x = width
    overlay.res_y = 720
    overlay.data = output
    overlay:update()
end

local function announce(message, seconds)
    notice = message
    notice_until = mp.get_time() + (seconds or 2)
    draw()
end

local function toggle_panel(name)
    if panel == name then panel = nil else panel = name end
    draw()
end

local function begin_dialog(options, picker)
    dialog = true
    panel = nil
    draw()
    options.closed = function()
        dialog = false
        draw()
    end
    picker(options)
end

local function expand_home(path)
    local home = os.getenv("HOME")
    if home and path == "~" then return home end
    if home and path:sub(1, 2) == "~/" then return home .. path:sub(2) end
    return path
end

local function complete_path(before_cursor, respond)
    if before_cursor:find("://", 1, true) then
        if respond then respond({}) end
        return
    end
    local directory = before_cursor:match("^(.*[/])") or ""
    local location = expand_home(directory == "" and "." or directory)
    local entries = utils.readdir(location) or {}
    local directories = {}
    for _, name in ipairs(utils.readdir(location, "dirs") or {}) do
        directories[name] = true
    end
    local show_hidden = before_cursor:sub(#directory + 1, #directory + 1) == "."
    local candidates = {}
    table.sort(entries)
    for _, name in ipairs(entries) do
        if show_hidden or name:sub(1, 1) ~= "." then
            candidates[#candidates + 1] = directories[name] and (name .. "/") or name
        end
    end
    local start = #directory + 1
    if respond then
        respond(candidates, start)
    else
        -- mpv 0.40 returns completions synchronously.
        return candidates, start
    end
end

local function path_prompt(prompt, submit)
    begin_dialog({
        prompt = prompt,
        default_text = "",
        complete = complete_path,
        submit = function(value)
            if value ~= "" then submit(expand_home(value)) end
        end,
    }, input.get)
end

local function open_media(append)
    path_prompt(append and "Queue file, folder or URL" or "Open file, folder or URL", function(path)
        local idle = prop("idle-active", true)
        local flags = "replace"
        if append then flags = idle and "append-play" or "append" end
        if not append or idle then mp.set_property_bool("pause", false) end
        local ok = mp.commandv("loadfile", path, flags)
        if append and ok then announce("Added to playlist") end
    end)
end

local function add_track(kind, caption)
    if prop("idle-active", true) then
        announce("Open media first")
        return
    end
    path_prompt("Load " .. caption .. " file", function(path)
        mp.command_native_async({kind .. "-add", path, "select"}, function(ok)
            announce(ok and (caption .. " loaded") or ("Could not load " .. caption))
        end)
    end)
end

local function playlist()
    local items = {}
    for index, entry in ipairs(prop("playlist", {})) do
        items[index] = ("%d   %s"):format(index, clean(entry.title or entry.filename))
    end
    if #items == 0 then
        announce("Playlist is empty")
        return
    end
    begin_dialog({
        prompt = "Playlist",
        items = items,
        default_item = math.max(prop("playlist-pos-1", 1), 1),
        submit = function(index)
            mp.set_property_bool("pause", false)
            mp.commandv("playlist-play-index", tostring(index - 1))
        end,
    }, input.select)
end

local track_names = {video = "Video", audio = "Audio", sub = "Subtitle"}
local track_properties = {video = "vid", audio = "aid", sub = "sid"}

local function track_label(track)
    local parts = {track_names[track.type] .. " " .. track.id}
    if track.lang then parts[#parts + 1] = track.lang end
    if track.title then parts[#parts + 1] = track.title end
    if track.codec then parts[#parts + 1] = track.codec end
    return clean(table.concat(parts, "  ·  "))
end

local function tracks()
    local entries = prop("track-list", {})
    if #entries == 0 then
        announce("No tracks available")
        return
    end
    local items, actions = {}, {}
    for _, track in ipairs(entries) do
        local property = track_properties[track.type]
        if property then
            local label = track_label(track)
            items[#items + 1] = (track.selected and "✓  " or "     ") .. label
            actions[#actions + 1] = {property, tostring(track.id), label}
        end
    end
    for _, kind in ipairs({"audio", "sub"}) do
        local label = track_names[kind] .. " off"
        items[#items + 1] = label
        actions[#actions + 1] = {track_properties[kind], "no", label}
    end
    begin_dialog({
        prompt = "Tracks",
        items = items,
        submit = function(index)
            local choice = actions[index]
            mp.set_property(choice[1], choice[2])
            if choice[1] == "sid" and choice[2] ~= "no" then mp.set_property_bool("sub-visibility", true) end
            announce(choice[3])
        end,
    }, input.select)
end

local function cycle_track(kind)
    local property = track_properties[kind]
    mp.commandv("no-osd", "cycle", property)
    local current = prop("current-tracks/" .. kind .. "/id")
    for _, track in ipairs(prop("track-list", {})) do
        if track.type == kind and track.id == current then
            if kind == "sub" then mp.set_property_bool("sub-visibility", true) end
            announce(track_label(track))
            return
        end
    end
    announce(track_names[kind] .. " off")
end

local function navigate(direction)
    local count = prop("playlist-count", 0)
    if count == 0 then return end
    if prop("idle-active", true) then
        mp.set_property_bool("pause", false)
        mp.commandv("playlist-play-index", direction > 0 and "0" or tostring(count - 1))
        return
    end
    mp.commandv(direction > 0 and "playlist-next" or "playlist-prev", "weak")
end

local function seek(amount, mode)
    local ok = mp.commandv("no-osd", "seek", tostring(amount), mode .. "+exact")
    if ok then
        announce(mode == "absolute" and ("Jump to " .. clock(amount)) or ("%+d seconds"):format(amount))
    elseif not prop("idle-active", true) then
        announce("Cannot seek here")
    end
end

local function jump()
    if prop("idle-active", true) or is_image() then return end
    begin_dialog({
        prompt = "Go to time (seconds or H:MM:SS)",
        submit = function(value)
            local first, second, third = value:match("^%s*(%d+):(%d%d?):(%d%d?)%s*$")
            local seconds
            if first then
                if tonumber(second) < 60 and tonumber(third) < 60 then
                    seconds = tonumber(first) * 3600 + tonumber(second) * 60 + tonumber(third)
                end
            else
                first, second = value:match("^%s*(%d+):(%d%d?)%s*$")
                if first and tonumber(second) < 60 then seconds = tonumber(first) * 60 + tonumber(second) end
                if not first then seconds = tonumber(value) end
            end
            if seconds and seconds >= 0 and seconds < math.huge then
                seek(seconds, "absolute")
            else
                announce("Enter a valid nonnegative time")
            end
        end,
    }, input.get)
end

local function volume(amount)
    mp.commandv("no-osd", "add", "volume", tostring(amount))
    announce(("Volume %.0f%%%s"):format(prop("volume", 0), prop("mute", false) and " · Muted" or ""))
end

local function arrow(axis, direction)
    if is_image() then
        if prop("video-zoom", 0) > 0 or prop("panscan", 0) > 0 then
            local name = "video-pan-" .. axis
            mp.set_property_number(name, clamp(prop(name, 0) - direction * 0.08, -0.5, 0.5))
        elseif axis == "x" then
            navigate(direction)
        end
    elseif axis == "x" then
        seek(direction * 10, "relative")
    else
        volume(-direction * 5)
    end
end

local function scale(direction)
    if prop("idle-active", true) then return end
    if is_image() then
        local zoom = direction == 0 and 0 or clamp(prop("video-zoom", 0) + direction * 0.25, 0, 4)
        mp.set_property_number("video-zoom", zoom)
        if zoom == 0 then
            mp.set_property_number("video-pan-x", 0)
            mp.set_property_number("video-pan-y", 0)
        end
        announce(("Zoom %.0f%%"):format(100 * 2 ^ zoom))
    else
        local factor = direction > 0 and 1.1 or 1 / 1.1
        local speed = direction == 0 and 1 or clamp(prop("speed", 1) * factor, 0.1, 8)
        mp.set_property_number("speed", speed)
        announce(("Speed %.2f×"):format(speed))
    end
end

local function bind(key, name, action, repeatable)
    mp.add_key_binding(key, name, function()
        if not dialog then action() end
    end, {repeatable = repeatable == true})
end

bind("q", "quit", function() mp.commandv("quit") end)
bind("ESC", "dismiss", function()
    panel, controls, notice_until = nil, false, 0
    draw()
end)
bind("?", "help", function() toggle_panel("help") end)
bind("i", "info", function()
    if prop("idle-active", true) then announce("Open media first") else toggle_panel("info") end
end)
bind("TAB", "controls", function()
    panel, controls, notice_until = nil, not controls, 0
    draw()
end)
bind("o", "open", function() open_media(false) end)
bind("Ctrl+o", "open-alt", function() open_media(false) end)
bind("O", "enqueue", function() open_media(true) end)
bind("l", "playlist", playlist)
bind("t", "tracks", tracks)
bind("n", "next", function() navigate(1) end)
bind("p", "previous", function() navigate(-1) end)
bind("SPACE", "play-pause", function()
    if prop("idle-active", true) then
        navigate(1)
    else
        local paused = not prop("pause", false)
        mp.set_property_bool("pause", paused)
        announce(paused and "Paused" or "Playing")
    end
end)
bind("s", "stop", function()
    panel = nil
    mp.commandv("stop", "keep-playlist")
    announce("Stopped")
end)
bind("LEFT", "left", function() arrow("x", -1) end, true)
bind("RIGHT", "right", function() arrow("x", 1) end, true)
bind("UP", "up", function() arrow("y", -1) end, true)
bind("DOWN", "down", function() arrow("y", 1) end, true)
bind("Ctrl+UP", "volume-up", function() volume(5) end, true)
bind("Ctrl+DOWN", "volume-down", function() volume(-5) end, true)
bind("WHEEL_UP", "wheel-volume-up", function() volume(5) end, true)
bind("WHEEL_DOWN", "wheel-volume-down", function() volume(-5) end, true)
bind("Shift+LEFT", "short-back", function() if not is_image() then seek(-3, "relative") end end, true)
bind("Shift+RIGHT", "short-forward", function() if not is_image() then seek(3, "relative") end end, true)
bind("Ctrl+LEFT", "long-back", function() if not is_image() then seek(-60, "relative") end end, true)
bind("Ctrl+RIGHT", "long-forward", function() if not is_image() then seek(60, "relative") end end, true)
bind("m", "mute", function()
    local muted = not prop("mute", false)
    mp.set_property_bool("mute", muted)
    announce(muted and "Muted" or "Unmuted")
end)
bind("+", "increase", function() scale(1) end, true)
bind("-", "decrease", function() scale(-1) end, true)
bind("=", "reset-scale", function() scale(0) end)
bind("f", "fit-fill", function()
    if not prop("current-tracks/video/id") then return end
    local fill = prop("panscan", 0) == 0
    mp.set_property_number("panscan", fill and 1 or 0)
    mp.set_property_number("video-zoom", 0)
    mp.set_property_number("video-pan-x", 0)
    mp.set_property_number("video-pan-y", 0)
    announce(fill and "Fill" or "Fit")
end)
bind("r", "rotate", function()
    if not prop("current-tracks/video/id") then return end
    local rotation = (mp.get_property_number("video-rotate", 0) + 90) % 360
    mp.set_property_number("video-rotate", rotation)
    announce(("Rotate %d°"):format(rotation))
end)
bind("e", "frame-forward", function() mp.commandv("no-osd", "frame-step") end, true)
bind("E", "frame-back", function() mp.commandv("no-osd", "frame-back-step") end, true)
bind("v", "subtitle-visibility", function()
    local visible = not prop("sub-visibility", true)
    mp.set_property_bool("sub-visibility", visible)
    announce(visible and "Subtitles visible" or "Subtitles hidden")
end)
bind("b", "audio-next", function() cycle_track("audio") end)
bind("j", "subtitle-next", function() cycle_track("sub") end)
bind("V", "subtitle-file", function() add_track("sub", "Subtitle") end)
bind("B", "audio-file", function() add_track("audio", "Audio") end)
bind("g", "jump", jump)
bind("S", "snapshot", function()
    mp.command_native_async({"screenshot", "video"}, function(ok, result)
        local filename = ok and type(result) == "table" and result.filename
        announce(ok and (filename and ("Saved " .. filename) or "Screenshot saved") or "Screenshot failed")
    end)
end)

mp.register_event("file-loaded", function()
    mp.set_property_number("panscan", 0)
    mp.set_property_number("video-zoom", 0)
    mp.set_property_number("video-pan-x", 0)
    mp.set_property_number("video-pan-y", 0)
    mp.set_property_number("video-rotate", 0)
    announce(is_image() and "Image" or "Space  Pause    Tab  Controls")
end)
mp.register_event("end-file", function(event)
    if event.reason == "error" then announce("Could not play media · " .. (event.error or "unknown error"), 5) end
end)
mp.observe_property("osd-dimensions", "native", draw)
mp.observe_property("idle-active", "bool", draw)
mp.add_periodic_timer(0.25, function()
    if controls or notice_until > 0 then
        if mp.get_time() >= notice_until then notice_until = 0 end
        draw()
    end
end)
