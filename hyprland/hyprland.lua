local fileManager = "nautilus"
local menu        = "vicinae toggle --query ''"
local mainMod     = "SUPER"

local function quickshellIpc(target, call)
    return "quickshell --path ~/.config/quickshell ipc call " .. target .. " " .. call
end

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

local renderXwaylandAtNativeResolution = { force_zero_scaling = true }
hl.config({ xwayland = renderXwaylandAtNativeResolution })

local neverSwitchToHdrForFullscreen = 0
hl.config({ render = { cm_auto_hdr = neverSwitchToHdrForFullscreen } })

local autostartMarker = "HYPR_AUTOSTART=1"
local autostartWorkspace = "special:magic"
local autostartWindowSeconds = 120
local function launchedByAutostart(window)
    local environ = io.open("/proc/" .. math.floor(window.pid) .. "/environ")
    if not environ then
        return false
    end
    local variables = "\0" .. environ:read("a")
    environ:close()
    return variables:find("\0" .. autostartMarker .. "\0", 1, true) ~= nil
end
local function sendAutostartWindowsToSpecialWorkspace()
    local subscription = hl.on("window.open_early", function(window)
        if window and window.pid and window.pid > 1 and launchedByAutostart(window) then
            hl.dispatch(hl.dsp.window.move({ workspace = autostartWorkspace, follow = false, window = window }))
        end
    end)
    hl.timer(function() subscription:remove() end, { timeout = autostartWindowSeconds * 1000, type = "oneshot" })
end

local servicesWithoutGraphicalSessionTarget = "fcitx5-daemon.service awww.service"
hl.on("hyprland.start", function ()
    hl.exec_cmd("vicinae server")
    hl.exec_cmd("quickshell")
    sendAutostartWindowsToSpecialWorkspace()
    hl.exec_cmd("env " .. autostartMarker .. " app-autostart")
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE"
        .. " && systemctl --user restart " .. servicesWithoutGraphicalSessionTarget
        .. " && systemctl --user restart hyprland-clients.target")
end)

hl.env("XCURSOR_THEME", "Notwaita-Black")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

hl.config({
    general = {
        gaps_in  = 5,
        gaps_out = 20,

        border_size = 2,

        col = {
            active_border   = { colors = {"rgba(33ccffee)", "rgba(00ff99ee)"}, angle = 45 },
            inactive_border = "rgba(595959aa)",
        },

        resize_on_border = false,
        allow_tearing    = false,

        layout = "dwindle",
    },

    decoration = {
        rounding       = 10,
        rounding_power = 2,

        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled      = true,
            range        = 4,
            render_power = 3,
            color        = 0xee1a1a1a,
        },

        blur = {
            enabled   = true,
            size      = 3,
            passes    = 1,
            vibrancy  = 0.1696,
        },
    },

    animations = {
        enabled = true,
    },
})

hl.plugin.load("/etc/hyprland/plugins/hyprbars.so")
if hl.plugin.hyprbars then
    local toggleMaximized = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']]
    hl.config({
        plugin = {
            hyprbars = {
                bar_height                 = 30,
                bar_color                  = "rgba(1f1f1ff2)",
                ["col.text"]                = "rgba(ffffffd9)",
                bar_text_size              = 13,
                bar_text_font              = "Inter",
                bar_text_align             = "left",
                bar_blur                   = true,
                bar_padding                = 12,
                bar_button_padding         = 8,
                bar_precedence_over_border = true,
                bar_buttons_alignment      = "right",
                idle_button_color          = "rgba(5d5d5dff)",
                on_double_click            = toggleMaximized,
            },
        },
    })

    hl.plugin.hyprbars.add_button({
        bg_color = "rgb(ff5f57)", fg_color = "rgba(00000000)", size = 13, icon = "",
        action   = [[hyprctl dispatch 'hl.dsp.window.close()']],
    })
    hl.plugin.hyprbars.add_button({
        bg_color = "rgb(28c840)", fg_color = "rgba(00000000)", size = 13, icon = "",
        action   = toggleMaximized,
    })
    hl.plugin.hyprbars.add_button({
        bg_color = "rgb(febc2e)", fg_color = "rgba(00000000)", size = 13, icon = "",
        action   = [[hyprctl dispatch 'hl.dsp.window.move({ workspace = "special:minimized", follow = false })']],
    })
end

hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1}    } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1}    } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}     } })
hl.curve("easy",           { type = "spring", mass = 1, stiffness = 71.2633, dampening = 15.8273644 })

hl.animation({ leaf = "global",        enabled = true,  speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",        enabled = true,  speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",       enabled = true,  speed = 4.79, spring = "easy" })
hl.animation({ leaf = "windowsIn",     enabled = true,  speed = 4.1,  spring = "easy",         style = "popin 87%" })
hl.animation({ leaf = "windowsOut",    enabled = true,  speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",        enabled = true,  speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true,  speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",          enabled = true,  speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",        enabled = true,  speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",      enabled = true,  speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true,  speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true,  speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true,  speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",    enabled = true,  speed = 4,    bezier = "easeOutQuint", style = "slide" })
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 4, bezier = "easeOutQuint", style = "slidevert top" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 4, bezier = "easeOutQuint", style = "slidevert bottom" })
hl.animation({ leaf = "zoomFactor",    enabled = true,  speed = 7,    bezier = "quick" })

hl.config({
    dwindle = {
        preserve_split = true,
    },
    master = {
        new_status = "master",
    },
    scrolling = {
        fullscreen_on_one_column = true,
    },
})

hl.config({
    misc = {
        force_default_wallpaper = -1,
        disable_hyprland_logo   = false,
        focus_on_activate      = true,
        session_lock_xray       = true,
    },
})

local clickToFocusScrollUnderCursor = 2
hl.config({
    input = {
        kb_layout    = "us",
        follow_mouse = clickToFocusScrollUnderCursor,
        sensitivity  = 0,

        touchpad = {
            natural_scroll = false,
        },
    },
})

hl.config({ cursor = { no_warps = true } })
hl.config({ binds = { hide_special_on_workspace_change = true } })

hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace"
})

local usKeycodes = {}
local function addKeycodes(firstEvdevCode, keys)
    local evdevToXkbOffset = 8
    for index, key in ipairs(keys) do
        usKeycodes[key] = firstEvdevCode + index - 1 + evdevToXkbOffset
    end
end
addKeycodes(1, {
    "escape", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "minus", "equal", "backspace",
    "tab", "q", "w", "e", "r", "t", "y", "u", "i", "o", "p", "bracketleft", "bracketright", "return",
})
addKeycodes(30, { "a", "s", "d", "f", "g", "h", "j", "k", "l", "semicolon", "apostrophe", "grave" })
addKeycodes(43, { "backslash", "z", "x", "c", "v", "b", "n", "m", "comma", "period", "slash" })
addKeycodes(57, { "space" })
addKeycodes(59, { "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10" })
addKeycodes(87, { "f11", "f12" })
addKeycodes(102, { "home", "up", "prior", "left", "right", "end", "down", "next", "insert", "delete" })

local function parseChord(text)
    local parts = {}
    for part in text:gmatch("[^+]+") do
        table.insert(parts, part:match("^%s*(.-)%s*$"))
    end
    local key = table.remove(parts):lower()
    local mods = {}
    for _, mod in ipairs(parts) do
        table.insert(mods, mod:upper())
    end
    table.sort(mods)
    return { mods = mods, key = key, id = table.concat(mods, " + ") .. " + " .. key }
end
local function sendChordOutsideBind(chord)
    local keycode = usKeycodes[chord.key]
    hl.timer(function()
        hl.dispatch(hl.dsp.send_shortcut({
            mods = table.concat(chord.mods, " "),
            key = keycode and "code:" .. keycode or chord.key,
        }))
    end, { timeout = 1, type = "oneshot" })
end
local function shortcutsById(shortcuts)
    local byId = {}
    for from, to in pairs(shortcuts) do
        byId[parseChord(from).id] = to
    end
    return byId
end

local shortcutsInEveryApp = {
    ["SUPER + A"] = "CTRL + A",
    ["SUPER + Z"] = "CTRL + Z",
    ["SUPER + F"] = "CTRL + F",
    ["SUPER + S"] = "CTRL + S",
    ["SUPER + O"] = "CTRL + O",
    ["SUPER + L"] = "CTRL + L",
    ["SUPER + T"] = "CTRL + T",
    ["SUPER + W"] = "CTRL + W",
    ["SUPER + SHIFT + Z"] = "CTRL + SHIFT + Z",
    ["SUPER + SHIFT + T"] = "CTRL + SHIFT + T",
}
local loadedAppShortcuts, shortcutsPerAppClass = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/app-shortcuts.lua")
if not loadedAppShortcuts then
    shortcutsPerAppClass = {}
end

local shortcutsInEveryAppById = shortcutsById(shortcutsInEveryApp)
local shortcutsPerAppClassById = {}
local chordsToBind = {}
for from in pairs(shortcutsInEveryApp) do
    chordsToBind[parseChord(from).id] = from
end
for class, shortcuts in pairs(shortcutsPerAppClass) do
    shortcutsPerAppClassById[class] = shortcutsById(shortcuts)
    for from in pairs(shortcuts) do
        chordsToBind[parseChord(from).id] = from
    end
end
for id, from in pairs(chordsToBind) do
    hl.bind(from, function()
        local window = hl.get_active_window()
        local appShortcuts = window and shortcutsPerAppClassById[window.class] or {}
        local to = appShortcuts[id] or shortcutsInEveryAppById[id] or from
        if to ~= "" then
            sendChordOutsideBind(parseChord(to))
        end
        return { ok = true }
    end, { auto_consuming = true })
end

hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd(quickshellIpc("capture", "open")))
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.exec_cmd(quickshellIpc("lock", "lock")))
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd(quickshellIpc("wallpaper", "toggle")))
hl.bind(mainMod .. " + K", hl.dsp.exec_cmd(quickshellIpc("phone", "toggle")))

hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + SHIFT + Q", function()
    local window = hl.get_active_window()
    local pid = window and tonumber(window.pid)
    if pid and pid > 1 then
        hl.exec_cmd("kill -TERM " .. math.floor(pid))
    end
end)
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd(menu))

local layoutBeforeFullscreen = {}
hl.bind("ALT + F", function()
    local window = hl.get_active_window()
    if not window then
        return
    end

    local saved = layoutBeforeFullscreen[window.address]
    if saved or window.fullscreen ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen({ action = "unset", window = window }))
        if saved then
            hl.dispatch(hl.dsp.window.float({ action = saved.floating and "set" or "unset", window = window }))
            layoutBeforeFullscreen[window.address] = nil
        end
        return
    end

    layoutBeforeFullscreen[window.address] = { floating = window.floating }
    hl.dispatch(hl.dsp.window.float({ action = "set", window = window }))
    hl.dispatch(hl.dsp.window.fullscreen({ action = "set", window = window }))
end)

local placementBeforeCentering = {}
local function returnToTiledLayout(window)
    hl.dispatch(hl.dsp.window.float({ action = "unset", window = window }))
end
hl.bind("ALT + SHIFT + F", function()
    local window = hl.get_active_window()
    if not window or window.fullscreen ~= 0 then
        return
    end

    local saved = placementBeforeCentering[window.address]
    if saved then
        placementBeforeCentering[window.address] = nil
        if window.floating then
            hl.dispatch(hl.dsp.window.resize({ x = saved.size.x, y = saved.size.y, window = window }))
            hl.dispatch(hl.dsp.window.move({ x = saved.at.x, y = saved.at.y, window = window }))
            if not saved.floating then
                returnToTiledLayout(window)
            end
        end
        return
    end

    placementBeforeCentering[window.address] = { at = window.at, size = window.size, floating = window.floating }
    local size = window.size
    hl.dispatch(hl.dsp.window.float({ action = "set", window = window }))
    hl.dispatch(hl.dsp.window.resize({ x = size.x, y = size.y, window = window }))
    hl.dispatch(hl.dsp.window.center({ window = window }))
end)
hl.on("window.close", function(event)
    if event.window then
        placementBeforeCentering[event.window.address] = nil
        layoutBeforeFullscreen[event.window.address] = nil
    end
end)

local windowSwitch = nil
local function sendWindowSwitcher(data)
    hl.dispatch(hl.dsp.event("windowSwitcher " .. data))
end
local function endWindowSwitch()
    local switch = windowSwitch
    windowSwitch = nil
    switch.timer:set_enabled(false)
    hl.dispatch(hl.dsp.submap("reset"))
    sendWindowSwitcher("close")
    return switch
end
local function finishWindowSwitch()
    local switch = endWindowSwitch()
    hl.dispatch(hl.dsp.focus({ window = "address:" .. switch.addresses[switch.index] }))
end
local function finishWindowSwitchOnSuperRelease()
    if windowSwitch and not hl.is_key_down("Super_L") and not hl.is_key_down("Super_R") then
        finishWindowSwitch()
    end
end
local function showWindowSwitch()
    sendWindowSwitcher("show " .. windowSwitch.index .. " " .. table.concat(windowSwitch.addresses, " "))
end
local function windowSwitchIndexOf(address)
    for index, candidate in ipairs(windowSwitch and windowSwitch.addresses or {}) do
        if candidate == address then
            return index
        end
    end
end
windowSwitcher = {
    select = function(address)
        local index = windowSwitchIndexOf(address)
        if index and index ~= windowSwitch.index then
            windowSwitch.index = index
            showWindowSwitch()
        end
    end,
    choose = function(address)
        local index = windowSwitchIndexOf(address)
        if index then
            windowSwitch.index = index
            finishWindowSwitch()
        end
    end,
}
local function switchWindow(step)
    if not windowSwitch then
        local windows = {}
        for _, window in ipairs(hl.get_windows()) do
            if window.mapped and window.workspace then
                table.insert(windows, window)
            end
        end
        if #windows < 2 then
            return
        end
        table.sort(windows, function(a, b) return a.focus_history_id < b.focus_history_id end)
        local addresses = {}
        for _, window in ipairs(windows) do
            table.insert(addresses, window.address)
        end
        windowSwitch = {
            addresses = addresses,
            index = 1,
            timer = hl.timer(finishWindowSwitchOnSuperRelease, { timeout = 30, type = "repeat" }),
        }
        hl.dispatch(hl.dsp.submap("windowSwitch"))
    end

    windowSwitch.index = (windowSwitch.index - 1 + step) % #windowSwitch.addresses + 1
    showWindowSwitch()
end
local function bindWindowSwitchKeys()
    hl.bind(mainMod .. " + Tab", function() switchWindow(1) end)
    hl.bind(mainMod .. " + SHIFT + Tab", function() switchWindow(-1) end)
end
bindWindowSwitchKeys()
hl.define_submap("windowSwitch", function()
    bindWindowSwitchKeys()
    hl.bind(mainMod .. " + left", function() switchWindow(-1) end)
    hl.bind(mainMod .. " + right", function() switchWindow(1) end)
    hl.bind(mainMod .. " + Escape", endWindowSwitch)
end)

local superTap = { held = false, combined = false, keydClipboardChord = false, pendingDashboard = nil }
local keydSendsClipboardKeyAfterReleasingSuperMs = 50
local function cancelPendingDashboard()
    if superTap.pendingDashboard then
        superTap.pendingDashboard:set_enabled(false)
        superTap.pendingDashboard = nil
    end
end
hl.bind("Super_L", function()
    cancelPendingDashboard()
    superTap.held = true
    superTap.combined = superTap.keydClipboardChord
end, { non_consuming = true })
hl.bind(mainMod .. " + Super_L", function()
    if superTap.held and not superTap.combined then
        superTap.pendingDashboard = hl.timer(function()
            superTap.pendingDashboard = nil
            hl.exec_cmd(quickshellIpc("dashboard", "toggle"))
        end, { timeout = keydSendsClipboardKeyAfterReleasingSuperMs, type = "oneshot" })
    end
    superTap.held = false
    superTap.keydClipboardChord = false
end, { release = true, non_consuming = true })
for _, key in ipairs({ "XF86Copy", "XF86Paste", "XF86Cut", "XF86Reload" }) do
    hl.bind(key, function()
        cancelPendingDashboard()
        superTap.keydClipboardChord = true
    end, { non_consuming = true, ignore_mods = true })
end

local keysAndButtonsThatCombineWithSuper = {
    "Return", "Tab", "space", "Escape", "BackSpace", "Delete", "Insert", "Home", "End",
    "Prior", "Next", "Left", "Right", "Up", "Down", "Print", "minus", "equal",
    "bracketleft", "bracketright", "backslash", "semicolon", "apostrophe", "grave",
    "comma", "period", "slash", "mouse:272", "mouse:273", "mouse:274", "mouse:275",
    "mouse:276", "mouse_up", "mouse_down", "mouse_left", "mouse_right",
}
for c in ("abcdefghijklmnopqrstuvwxyz0123456789"):gmatch(".") do
    table.insert(keysAndButtonsThatCombineWithSuper, c)
end
for i = 1, 12 do
    table.insert(keysAndButtonsThatCombineWithSuper, "F" .. i)
end
for _, key in ipairs(keysAndButtonsThatCombineWithSuper) do
    hl.bind(key, function()
        if superTap.held then
            superTap.combined = true
        end
    end, { non_consuming = true, ignore_mods = true })
end

local function closeLauncherUnlessCursorInside()
    local cursor = hl.get_cursor_pos()
    if not cursor then
        return
    end
    for _, layer in ipairs(hl.get_layers({ namespace = "vicinae" })) do
        local inside = cursor.x >= layer.x and cursor.x < layer.x + layer.w
            and cursor.y >= layer.y and cursor.y < layer.y + layer.h
        if layer.mapped and not inside then
            hl.exec_cmd("vicinae close")
        end
    end
end

for _, button in ipairs({ "mouse:272", "mouse:273", "mouse:274" }) do
    hl.bind(button, function()
        hl.dispatch(hl.dsp.event("pointerPressed"))
        closeLauncherUnlessCursorInside()
    end, { non_consuming = true, ignore_mods = true })
end

hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

for workspace = 1, 10 do
    local digitKey = workspace % 10
    hl.bind("ALT + " .. digitKey, hl.dsp.focus({ workspace = workspace }))
    hl.bind("ALT + SHIFT + " .. digitKey, hl.dsp.window.move({ workspace = workspace }))
end

hl.bind("ALT + N", hl.dsp.focus({ workspace = "empty" }))
hl.bind("ALT + SHIFT + N", hl.dsp.window.move({ workspace = "empty" }))

local function focusAdjacentWorkspaceWithoutWrapping(direction)
    local current = hl.get_active_workspace()
    if not current or not current.id then
        return
    end
    local target
    local distance = math.huge
    for _, workspace in ipairs(hl.get_workspaces()) do
        local id = workspace.id
        if id and id > 0 then
            local offset = (id - current.id) * direction
            if offset > 0 and offset < distance then
                target = id
                distance = offset
            end
        end
    end
    if target then
        hl.dispatch(hl.dsp.focus({ workspace = target }))
    end
end
hl.bind("CTRL + left", function() focusAdjacentWorkspaceWithoutWrapping(-1) end)
hl.bind("CTRL + right", function() focusAdjacentWorkspaceWithoutWrapping(1) end)
hl.bind("CTRL + up", hl.dsp.exec_cmd(quickshellIpc("overview", "toggle")))

for key, inputMethod in ipairs({ "keyboard-us", "mozc", "chewing" }) do
    hl.bind("CTRL + F" .. key, hl.dsp.exec_cmd("fcitx5-remote -s " .. inputMethod
        .. " && " .. quickshellIpc("inputMethod", "selected " .. inputMethod)))
end

hl.bind(mainMod .. " + CTRL + SPACE", hl.dsp.exec_cmd("hypr-toggle-kana"))

hl.bind("ALT + S", hl.dsp.workspace.toggle_special("magic"))
hl.bind("ALT + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))
hl.bind(mainMod .. " + ALT + M",         hl.dsp.workspace.toggle_special("minimized"))

hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, repeating = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",  hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"),                  { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown",hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"),                  { locked = true, repeating = true })

hl.bind("XF86AudioNext",  hl.dsp.exec_cmd(quickshellIpc("media", "next")),      { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(quickshellIpc("media", "playPause")), { locked = true })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd(quickshellIpc("media", "playPause")), { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd(quickshellIpc("media", "previous")),  { locked = true })
hl.bind("XF86AudioStop",  hl.dsp.exec_cmd(quickshellIpc("media", "stop")),      { locked = true })

hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})

hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

hl.window_rule({
    name  = "float-picture-in-picture",
    match = { title = "^(Picture-in-Picture|Picture in picture)$" },

    float = true,
})

hl.window_rule({
    name  = "float-windscribe",
    match = { class = "^(Windscribe2?|windscribe)$" },

    float  = true,
    center = true,
})

hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },

    move  = "20 monitor_h-120",
    float = true,
})

hl.layer_rule({
    name    = "phone-draws-its-own-motion",
    match   = { namespace = "^quickshell-phone$" },

    no_anim = true,
})

hl.layer_rule({
    name    = "pet-draws-its-own-motion",
    match   = { namespace = "^quickshell-pet(-sky)?$" },

    no_anim = true,
})

hl.layer_rule({
    name    = "video-wallpaper-above-awww",
    match   = { namespace = "^quickshell-wallpaper-transition$" },
    order   = -1,
})

hl.layer_rule({
    name    = "capture-preview-priority",
    match   = { namespace = "^quickshell-capture-region$" },
    order   = -100,
})

hl.layer_rule({
    name    = "capture-toolbar-priority",
    match   = { namespace = "^quickshell-capture-toolbar$" },
    order   = -101,
})
