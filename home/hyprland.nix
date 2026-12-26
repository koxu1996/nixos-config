# Hyprland window manager, shared by every host: hy3 tiling, the Quickshell bar's launcher,
# tools and media keys, the drop-down terminal on ` and, on the MacBook (notch), fullscreen that
# keeps the black bar row; elsewhere real fullscreen. Monitors and host specifics: hosts/<name>/home.nix.
# Also the clutch HUD's layer rules and shortcuts.
{ pkgs, lib, config, clutch, ... }:
let
  # mainMod (ALT) as printed on the keycap for the cheat sheet: the MacBook's Cmd sends Alt
  # (hid_apple swap_opt_cmd=1).
  mainModLabel = if pkgs.stdenv.hostPlatform.isAarch64 then "⌘" else "Alt";
  # Fullscreen: on a notched panel (my.look.notchGap > 0) keep the bar row beside the notch;
  # elsewhere (the workstation: games, gamescope) real fullscreen.
  # The focused window, if it is actually on screen. Closing the drop-down terminal hides its
  # special workspace without a new focus event, so the hidden dropterm stays the "active"
  # window on an empty workspace, and mainMod + f would toggle fullscreen on it (flashing the
  # bar's fullscreen strip, and leaving the drop-down fullscreen next time it opens).
  # Approval dialogs (the linux-passkey dialog, pinentry) are left alone too: they can't
  # resize, so a fullscreen one sits in the top-left corner over an undrawn, flickering screen.
  shownActiveWindow = ''
    local function shown_active_window()
      local w = hl.get_active_window()
      local ws = w and w.workspace
      local mon = w and w.monitor
      if not (ws and mon) then return nil end
      local onscreen = ws.special and mon.active_special_workspace or mon.active_workspace
      if not (onscreen and onscreen.id == ws.id) then return nil end
      if w.class == "io.github.koxu1996.LinuxPasskey.Dialog" or (w.class and w.class:find("pinentry")) then
        return nil
      end
      return w
    end
  '';
  fullscreen =
    shownActiveWindow + (if config.my.look.notchGap > 0 then ''
      -- Fullscreen that keeps the top bar (it sits beside the MacBook notch): a window that
      -- goes fullscreen (mainMod + f, or the app itself, e.g. video) is laid out maximized,
      -- below the bar's reserved 32 px, while the app is still told it is fullscreen.
      -- (fullscreen_state: internal 1 = maximized, client 2 = fullscreen.)
      hl.on("window.fullscreen", function(w)
        if w and w.fullscreen == 2 then
          hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 1, client = 2, action = "set", window = w }))
        end
      end)

      -- On a workspace with such a window (f[1]: a maximized window) there are no gaps and the
      -- window drops its border and rounding: it fills everything below the bar row, which
      -- turns black (see shell.qml) and keeps it clear of the notch.
      hl.workspace_rule({ workspace = "f[1]", gaps_out = 0 })
      hl.window_rule({
        name = "fullscreen-edges",
        match = { float = false, workspace = "f[1]" },
        border_size = 0,
        rounding = 0,
      })

      -- mainMod + f toggles it; a window in that state (internal 1) goes back to normal.
      hl.bind(key(mainMod, "f"), function()
        local w = shown_active_window()
        if not w then return end
        if w.fullscreen ~= 0 then
          hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, action = "set", window = w }))
        else
          hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 1, client = 2, action = "set", window = w }))
        end
      end, help("Windows", M .. " F", "Maximize / fullscreen (toggle)"))
    '' else ''
      -- Make the current focus fullscreen with mainMod + f.
      hl.bind(key(mainMod, "f"), function()
        local w = shown_active_window()
        if w then hl.dispatch(hl.dsp.window.fullscreen({ window = w })) end
      end, help("Windows", M .. " F", "Maximize / fullscreen (toggle)"))
    '');
in
{
  wayland.windowManager.hyprland = {
    enable = true;
    # Lua config (hyprlang is deprecated). Home Manager generates ~/.config/hypr/hyprland.lua:
    # plugin loads first, then this extraConfig, then the systemd start/shutdown hooks.
    # API reference: ${pkgs.hyprland}/share/hypr/stubs/hl.meta.lua and https://wiki.hypr.land/Configuring/Start/
    configType = "lua";
    plugins = [
      # Proper i3-like tilling.
      pkgs.hyprlandPlugins.hy3
    ];
    extraConfig = ''
      local hy3 = hl.plugin.hy3 -- nil until the plugin is loaded (see keybindings).

      -------------------
      --- ENVIRONMENT ---
      -------------------

      hl.env("XCURSOR_THEME", "phinger-cursors-light")
      hl.env("XCURSOR_SIZE", "24")

      -----------------
      --- VARIABLES ---
      -----------------

      -- Keycodes (unviresal for all layouts)
      -- Note: they were obtained with *xmodmap*, you might add
      -- more if something is not listed here.
      local kc = {
        Escape = 9,
        ["1"] = 10, ["2"] = 11, ["3"] = 12, ["4"] = 13, ["5"] = 14,
        ["6"] = 15, ["7"] = 16, ["8"] = 17, ["9"] = 18, ["0"] = 19,
        minus = 20, plus = 21, BackSpace = 22,
        q = 24, w = 25, e = 26, r = 27, t = 28, y = 29, u = 30, i = 31, o = 32, p = 33,
        Return = 36, Control_L = 37,
        a = 38, s = 39, d = 40, f = 41, g = 42, h = 43, j = 44, k = 45, l = 46,
        grave = 49,
        z = 52, x = 53, c = 54, v = 55, b = 56, n = 57, m = 58,
        Space = 65, Print = 107,
        Home = 110, Up = 111, Prior = 112, Left = 113, Right = 114, End = 115, Down = 116, Next = 117,
      }

      -- Build a bind key string, e.g. key("ALT + SHIFT", "q") -> "ALT + SHIFT + code:24".
      local function key(mods, name)
        local code = "code:" .. kc[name]
        if mods == "" then
          return code
        end
        return mods .. " + " .. code
      end

      -- The mainMod + / cheat sheet (the bar's Shortcuts.qml) lists the live binds by their
      -- descriptions, "group<TAB>keys<TAB>what it does". Keys as on the keycaps: binds by
      -- keycode (key() above) are by position, so the QWERTY letter printed there. Binds
      -- without a description show up there as undocumented.
      local M = "${mainModLabel}"
      local function help(group, keys, text, opts)
        local o = {}
        for k, v in pairs(opts or {}) do o[k] = v end
        o.description = group .. "\t" .. keys .. "\t" .. text
        return o
      end

      -------------------
      --- MY PROGRAMS ---
      -------------------

      -- Preferred terminal emulator (configured in home/look/terminal.nix).
      local terminal = "kitty"

      -- Application launcher: the Quickshell bar's Launcher.qml.
      local launcher = "quickshell ipc -c bar call launcher toggle"

      -----------------
      --- AUTOSTART ---
      -----------------

      hl.on("hyprland.start", function()
        -- NOTE: the bar is Quickshell, started as a systemd user service (programs.quickshell), not here.
        -- Night light: hyprsunset (user service, home/look/quickshell.nix), scheduled by
        -- the bar's Glow (gamma-ramp night-light tools don't work on the Asahi display).
        -- Launch wallpaper.
        hl.exec_cmd("hyprpaper")
        -- Notifications: Quickshell is the daemon (NotificationService), not mako.
        -- Run XDG autostart entries.
        hl.exec_cmd("dex -a -e Hyprland")
      end)

      -- Monitors: per host (hosts/<name>/home.nix).

      ---------------------
      --- LOOK AND FEEL ---
      ---------------------

      hl.config({
        -- https://wiki.hyprland.org/Configuring/Variables/#general
        general = {
          -- Make window border bolder.
          border_size = 2,

          col = {
            -- Green-orange border for active window.
            active_border = { colors = { "rgba(33fe9cee)", "rgba(fe8d33ee)" }, angle = 45 },
          },

          -- Use hy3 plugin layout.
          layout = "hy3",
        },

        -- https://wiki.hyprland.org/Configuring/Variables/#misc
        misc = {
          -- Disable fucking anime mascot.
          force_default_wallpaper = 0,

          -- No weird slogans on desktop.
          disable_splash_rendering = true,

          -- A window opening behind a fullscreen one stays behind instead of taking focus and
          -- dropping the fullscreen (default 2). E.g. an agent in the drop-down terminal runs
          -- `code file`: VS Code opens on the drop-down's special workspace and used to knock
          -- the terminal out of fullscreen before evict_from_dropterm moved it away.
          on_focus_under_fullscreen = 0,
        },

        -- https://wiki.hyprland.org/Configuring/Variables/#decoration
        decoration = {
          -- Minor rounding around windows.
          rounding = 4,
          -- Light blur behind translucent surfaces (the clutch HUD card).
          blur = {
            size = 3,
          },

          -- Don't dim the screen behind a shown special workspace (the drop-down terminal).
          dim_special = 0,
        },

        -- https://wiki.hyprland.org/Configuring/Variables/#animations
        animations = {
          enabled = false, -- All animations are just an unnecessary slowdown.
        },

        cursor = {
          enable_hyprcursor = false,
          no_warps = true, -- Prevent jumping to the focused window e.g. floating terminal.
          no_hardware_cursors = true, -- Fixes locked/stuck cursor in CS2 and other XWayland games.
        },

        -------------
        --- INPUT ---
        -------------

        -- https://wiki.hyprland.org/Configuring/Variables/#input
        input = {
          -- Layouts, switched from the bar (KeyboardChip, "DV"/"PL"):
          -- 1. PL, Dvorak programmer (dvp): the default.
          -- 2. PL programmer (the plain pl layout: QWERTY, Polish letters on AltGr).
          kb_layout = "pl,pl",
          kb_variant = "dvp,",
          kb_options = "caps:shiflock", -- I want CapsLock to affect numbers row.

          -- Cursor focus detatched from keyboard focus.
          follow_mouse = 2,

          -- Prevent automatic focus switch when hovering a window under the floating one.
          float_switch_override_focus = false,

          -- Windows behind a shown special workspace (the drop-down terminal) stay clickable.
          special_fallthrough = true,

          -- Touchpad (laptops; ignored without one):
          -- - no inverted scrolling
          -- - 1 finger is left, 2 fingers are right, 3 fingers are middle button
          -- - tap to click
          touchpad = {
            natural_scroll = false,
            tap_button_map = "lrm",
            tap_to_click = true,
            -- Physical click: 1 finger left, 2 right, 3 middle (libinput's Apple default;
            -- Hyprland otherwise forces bottom-corner button areas).
            clickfinger_behavior = true,
          },
        },

        -------------------------
        --- HYPRLAND SPECIFIC ---
        -------------------------
        ecosystem = {
          no_update_news = true, -- Prevent popup on Hyprland update.
          no_donation_nag = true, -- Prevent the twice-a-year donation popup.
        },
      })

      -- Disable all workspaces animations.
      hl.animation({ leaf = "workspaces", enabled = false })

      -------------------
      --- KEYBINDINGS ---
      -------------------

      local mainMod = "ALT" -- Sets "ALT" key as main modifier (on nixAir Cmd sends Alt: hid_apple swap_opt_cmd=1).
      local sup = "SUPER"

      -- https://wiki.hyprland.org/Configuring/Binds/

      -- Exit compositor on mainMod + SHIFT + e.
      hl.bind(key(mainMod .. " + SHIFT", "e"), hl.dsp.exit(), help("System", M .. " Shift E", "Exit Hyprland"))

      -- Open launcher with mainMod + d.
      hl.bind(key(mainMod, "d"), hl.dsp.exec_cmd(launcher), help("Apps", M .. " D", "Launcher (apps, commands; : for emoji)"))

      -- Shortcut cheat sheet (the bar's Shortcuts.qml) on mainMod + /, by key name: / is
      -- wherever the layout puts it.
      hl.bind(mainMod .. " + slash", hl.dsp.exec_cmd("quickshell ipc -c bar call shortcuts toggle"),
        help("Help", M .. " /", "This cheat sheet"))

      -- Passwords: the pkee popup (home/pkee.nix) on mainMod + code:33 (QWERTY's P, the letter l
      -- on Dvorak). --db explicitly: Home Manager's session variables (PKEE_DB) don't reach Hyprland.
      hl.bind(key(mainMod, "p"), hl.dsp.exec_cmd("${lib.getExe config.programs.pkee.package} --db ${config.programs.pkee.database}"), help("Apps", M .. " P", "Passwords (pkee)"))

      -- Drop-down terminal on ` (backtick): kitty running zmx session "drop" (so the shell
      -- survives closing the window; zmx passes output through, so kitty's own scrollback works),
      -- on the special workspace "dropterm". Started on first use; the
      -- window rule "dropterm" below puts it there and styles it.
      -- Whether the drop-down should be on screen: only ` (and the eviction below) change it.
      -- Hyprland brings a special workspace back whenever its window gets focus again, e.g. when
      -- a bar popup that held the keyboard closes and focus returns to "the last window", the
      -- hidden drop-down (on an empty workspace there is no other window to hand it to). The
      -- workspace.special_active hook below hides it again whenever it shows up unwanted.
      local dropterm_wanted = false
      local function toggle_dropterm()
        for _, w in ipairs(hl.get_windows()) do
          if w.class == "dropterm" then
            -- Moved off its special workspace (mainMod + SHIFT + digit while it had focus): the
            -- toggle would only flip an empty special workspace and it would stay put. Put it
            -- back, hidden; the next press shows it again.
            local ws = w.workspace
            if not (ws and ws.name == "special:dropterm") then
              dropterm_wanted = false
              hl.dispatch(hl.dsp.window.move({ workspace = "special:dropterm", follow = false, window = w }))
              return
            end
            local special = hl.get_active_special_workspace()
            local hiding = special and special.name == "special:dropterm"
            dropterm_wanted = not hiding
            hl.dispatch(hl.dsp.workspace.toggle_special("dropterm"))
            -- Hiding leaves the drop-down the focused window. Anything that later hands focus
            -- back to "the last window" (a bar popup closing, which held the keyboard) would
            -- focus it and bring its workspace back. Focus the regular workspace's most recent
            -- window instead, or the empty workspace itself.
            if hiding then
              local regular = w.monitor and w.monitor.active_workspace or hl.get_active_workspace()
              if regular then
                local best
                for _, o in ipairs(hl.get_windows()) do
                  if o.workspace and o.workspace.id == regular.id and o.mapped
                      and (not best or o.focus_history_id < best.focus_history_id) then
                    best = o
                  end
                end
                hl.dispatch(best and hl.dsp.focus({ window = best }) or hl.dsp.focus({ workspace = regular.id }))
              end
            end
            return
          end
        end
        -- Not running yet: start it (the rule puts it on the special workspace) and show
        -- that workspace, which a new window landing there doesn't do by itself.
        hl.exec_cmd("kitty --class dropterm -o background_opacity=1.0 zmx attach drop") -- opaque, unlike normal windows (0.96)
        dropterm_wanted = true
        hl.dispatch(hl.dsp.workspace.toggle_special("dropterm"))
      end
      -- Hyprland 0.56 bug (KeybindManager.cpp, the release path): a plain bind also fires on the
      -- key's *release* when it was pressed with mods that were let go first. So typing ~
      -- (Shift + this key on Dvorak) and lifting Shift a moment before the key opened the
      -- drop-down. Shift + key is noted (non_consuming, so ~ still types) and cleared on its
      -- normal release; the stray release that follows a noted press is ignored.
      local tilde_pressed = false
      hl.bind(key("SHIFT", "grave"), function() tilde_pressed = true end, { non_consuming = true })
      hl.bind(key("SHIFT", "grave"), function() tilde_pressed = false end, { non_consuming = true, release = true })
      hl.bind(key("", "grave"), function()
        if tilde_pressed then
          tilde_pressed = false
          return
        end
        toggle_dropterm()
      end, help("Apps", "`", "Drop-down terminal"))

      -- While the drop-down is shown its special workspace has focus, so anything started then
      -- (launcher, a link from the terminal, ...) would open there and hide/show with it. Move such
      -- windows to the monitor's regular workspace, focus them and hide the drop-down.
      -- Except pinentry and the linux-passkey dialog (confirm for sudo, gpg signing): a
      -- short-lived dialog asked for from the terminal itself, so it stays on top of it.
      local function evict_from_dropterm(w)
        if not w then return end
        -- A freshly started drop-down (after the last one was closed) maps on its special
        -- workspace without taking focus (no active border), so focus it once it's open.
        if w.class == "dropterm" then
          hl.dispatch(hl.dsp.focus({ window = w }))
          return
        end
        if w.class and (w.class:find("pinentry") or w.class == "io.github.koxu1996.LinuxPasskey.Dialog") then return end
        local ws = w.workspace
        if not (ws and ws.special and ws.name == "special:dropterm") then return end
        local regular = w.monitor and w.monitor.active_workspace or hl.get_active_workspace()
        if not regular then return end
        hl.dispatch(hl.dsp.window.move({ workspace = regular.id, follow = false, window = w }))
        dropterm_wanted = false
        hl.dispatch(hl.dsp.workspace.toggle_special("dropterm"))
        hl.dispatch(hl.dsp.focus({ window = w }))
      end
      hl.on("window.open", evict_from_dropterm)
      hl.on("workspace.special_active", function()
        local special = hl.get_active_special_workspace()
        if special and special.name == "special:dropterm" and not dropterm_wanted then
          hl.dispatch(hl.dsp.workspace.toggle_special("dropterm"))
        end
      end)

      -- Lock screen on sup + l, by key name (the letter l on Dvorak), not keycode: code:46
      -- is QWERTY's L, which types n here. One instance only.
      hl.bind(sup .. " + l", hl.dsp.exec_cmd("pidof hyprlock || hyprlock"), help("System", "Super L", "Lock the screen"))

      -- Open file browser with mainMod + n.
      hl.bind(key(mainMod, "n"), hl.dsp.exec_cmd("kitty nnn"), help("Apps", M .. " N", "File browser (nnn)"))

      ${fullscreen}

      -- Toggle floating mode of focused window with mainMod + SHIFT + Space.
      hl.bind(key(mainMod .. " + SHIFT", "Space"), hl.dsp.window.float({ action = "toggle" }), help("Windows", M .. " Shift Space", "Float / tile the window"))

      -- Kill focused window with mainMod + SHIFT + q.
      hl.bind(key(mainMod .. " + SHIFT", "q"), hl.dsp.window.close(), help("Windows", M .. " Shift Q", "Close the window"))

      -- NOTE: plugins load after the first config pass, which then reloads; hy3 is nil until then.
      if hy3 then
        -- Move focus with mainMod + h/j/k/l, move window with mainMod + SHIFT + h/j/k/l.
        for name, dir in pairs({ h = "l", j = "d", k = "u", l = "r" }) do
          hl.bind(key(mainMod, name), hy3.move_focus(dir), help("Windows", M .. " H J K L", "Focus left / down / up / right"))
          hl.bind(key(mainMod .. " + SHIFT", name), hy3.move_window(dir), help("Windows", M .. " Shift H J K L", "Move the window left / down / up / right"))
        end

        -- Sway layout bindings, mapped onto hy3 groups.
        hl.bind(key(mainMod, "v"), hy3.make_group("h"), help("Layout", M .. " V", "Next window opens beside (split horizontally)"))
        hl.bind(key(mainMod, "b"), hy3.make_group("v"), help("Layout", M .. " B", "Next window opens below (split vertically)"))
        hl.bind(key(mainMod, "w"), hy3.change_group("toggletab"), help("Layout", M .. " W", "Tabbed group (toggle)"))
        hl.bind(key(mainMod, "e"), hy3.change_group("opposite"), help("Layout", M .. " E", "Flip the split direction"))
        hl.bind(key(mainMod, "a"), hy3.change_focus("raise"), help("Layout", M .. " A", "Focus the parent group"))
        hl.bind(key(mainMod, "Space"), hy3.toggle_focus_layer(), help("Layout", M .. " Space", "Focus tiled ↔ floating windows"))
      end

      -- Switch workspaces with mainMod + [0-9].
      -- Move active window to a workspace (silently) with mainMod + SHIFT + [0-9].
      for i = 1, 10 do
        local digit = tostring(i % 10) -- 10 maps to key 0
        hl.bind(key(mainMod, digit), hl.dsp.focus({ workspace = i }), help("Workspaces", M .. " 1…0", "Go to workspace 1…10"))
        hl.bind(key(mainMod .. " + SHIFT", digit), hl.dsp.window.move({ workspace = i, follow = false }), help("Workspaces", M .. " Shift 1…0", "Send the window to workspace 1…10"))
      end

      -- Start terminal with mainMod + Enter.
      hl.bind(key(mainMod, "Return"), hl.dsp.exec_cmd(terminal), help("Apps", M .. " Enter", "Terminal (kitty)"))


      -- Screenshots through the bar's Tools (home/look/quickshell/tools/screenshot.sh):
      -- Print = region (or click a window) -> clipboard, Shift + Print = active window -> /tmp.
      local tools = "quickshell ipc -c bar call tools "
      hl.bind(key("", "Print"), hl.dsp.exec_cmd(tools .. "screenshot region"), help("Screenshots", "Print", "Region (or click a window) → clipboard"))
      hl.bind(key("SHIFT", "Print"), hl.dsp.exec_cmd(tools .. "screenshot window"), help("Screenshots", "Shift Print", "Active window → /tmp"))

      -- Volume: through the bar (VolumeService.qml), so the keys pick the same output as its
      -- slider (never the MacBook's raw speakers) and step along its curve (3 dB per step,
      -- never above its top). Allowed while the screen is locked.
      local volume_keys = "quickshell ipc -c bar call volume "
      local volume = { locked = true, repeating = true }
      hl.bind(key("SHIFT", "Next"), hl.dsp.exec_cmd(volume_keys .. "up"), help("Media", "Shift PgDn", "Volume up", volume))
      hl.bind(key("SHIFT", "Prior"), hl.dsp.exec_cmd(volume_keys .. "down"), help("Media", "Shift PgUp", "Volume down", volume))
      hl.bind(key("SHIFT", "Home"), hl.dsp.exec_cmd(volume_keys .. "mute"), help("Media", "Shift Home", "Mute the output", volume))
      hl.bind(key("SHIFT", "End"), hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), help("Media", "Shift End", "Mute the microphone", volume))

      local media = { locked = true, repeating = true }
      hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(volume_keys .. "up"), help("Media", "Volume keys", "Volume up / down / mute", media))
      hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(volume_keys .. "down"), help("Media", "Volume keys", "Volume up / down / mute", media))
      hl.bind("XF86AudioMute", hl.dsp.exec_cmd(volume_keys .. "mute"), help("Media", "Volume keys", "Volume up / down / mute", { locked = true }))

      -- Play/pause, next, previous: through the Quickshell bar (MediaService), so the keys
      -- drive the same player as the media widget (playerctl picks its own).
      local mpris = "quickshell ipc -c bar call media "
      hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(mpris .. "playPause"), help("Media", "Media keys", "Play / pause, next, previous", { locked = true }))
      hl.bind("XF86AudioNext", hl.dsp.exec_cmd(mpris .. "next"), help("Media", "Media keys", "Play / pause, next, previous", { locked = true }))
      hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(mpris .. "previous"), help("Media", "Media keys", "Play / pause, next, previous", { locked = true }))

      -- Screen brightness (laptops; no backlight device elsewhere, so a no-op).
      local brightness = { locked = true, repeating = true }
      hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl -q set 10%+"), help("Media", "Brightness keys", "Screen brightness", brightness))
      hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -q set 10%-"), help("Media", "Brightness keys", "Screen brightness", brightness))

      -- Mouse bindings.
      -- Move window with mainMod + LBM.
      hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), help("Windows", M .. " drag", "Move the window", { mouse = true })) -- NOTE: hy3 move_window is broken for floating windows.
      -- Resize window with mainMod + RBM.
      hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), help("Windows", M .. " right-drag", "Resize the window", { mouse = true }))

      ------------------------------
      --- WINDOWS AND WORKSPACES ---
      ------------------------------

      -- Drop-down terminal (see toggle_dropterm): floating, 70 % × 35 % near the bottom (where the
      -- old drop-down sat), on its special workspace; 1 px border in the bar's lime (focused) / border grey, rounding 14,
      -- shadow (on by default), no blur (it is started fully opaque, see toggle_dropterm).
      hl.window_rule({
        name = "dropterm",
        match = { class = "dropterm" },
        workspace = "special:dropterm",
        float = true,
        size = "monitor_w*0.7 monitor_h*0.35",
        move = "monitor_w*0.15 monitor_h*0.6",
        rounding = 14,
        border_size = 1,
        border_color = "rgb(c5f36a) rgb(2a2f38)",
        no_blur = true,
      })

      -- linux-passkey approval dialog: floating and centred.
      hl.window_rule({
        name = "passkey-dialog",
        match = { class = "io\\.github\\.koxu1996\\.LinuxPasskey\\.Dialog" },
        float = true,
        center = true,
        no_anim = true,
      })

      -- pkee popup: a floating, centred launcher rather than a tiled window.
      hl.window_rule({
        name = "pkee",
        match = { class = "pkee" },
        float = true,
        size = "720 440",
        center = true,
      })

      -- File chooser (yazi through termfilechooser, home/yazi.nix): a floating, centred dialog.
      hl.window_rule({
        name = "filechooser",
        match = { class = "filechooser" },
        float = true,
        size = "1100 650",
        center = true,
      })

      -- LocalSend: a floating, centred window, like Omarchy's.
      hl.window_rule({
        name = "localsend",
        match = { class = "(org\\.localsend\\.)?localsend(_app)?" },
        float = true,
        size = "1100 700",
        center = true,
      })

      -- Keep the demo HUD out of screen shares (needs the patched Hyprland,
      -- see hyprland-noscreenshare/; stock Hyprland draws a black box instead).
      hl.layer_rule({
        name = "noscreenshare-demo",
        match = { namespace = "^noscreenshare-demo$" },
        no_screen_share = true,
      })

      -- The bar and the Claude dock (Quickshell): translucent slate (Theme.barSurface) over
      -- a blur of what's behind, so they read as one material on any wallpaper or window.
      -- ignore_alpha: only their painted parts (the dock's surface is mostly transparent).
      for _, ns in ipairs({ "quickshell-bar", "claude-dock" }) do
        hl.layer_rule({
          name = ns .. "-blur",
          match = { namespace = "^" .. ns .. "$" },
          blur = true,
          ignore_alpha = 0.3,
        })
      end

      -- clutch HUD (run `clutch` from the launcher): hidden from screen shares and from its
      -- own captures (needs the patched Hyprland), blurred behind the card.
      hl.layer_rule({
        name = "clutch-hud",
        match = { namespace = "^clutch-hud$" },
        no_screen_share = true,
        blur = true,
        ignore_alpha = 0.3,
        no_anim = true,
      })

      -- clutch HUD shortcuts (Hyprland global shortcuts, appid "hud"). Bound by key name, not
      -- keycode, so they follow the Dvorak layout; the description's "hud:<action>" prefix
      -- is how the HUD finds them for its key hints.
      for _, b in ipairs({
        { "h", "capture", "Capture screen" },
        { "d", "ask", "Process screenshots" },
        { "g", "dismiss", "Reset HUD" },
        { "a", "toggle", "Show or hide HUD" },
        { "semicolon", "quit", "Quit HUD" },
        { "t", "transcribe", "Transcribe audio" },
        { "Tab", "answering", "Start or stop my answer" },
        { "c", "copy", "Copy answer" },
        { "e", "scrollUp", "Scroll answer up" },
        { "u", "scrollDown", "Scroll answer down" },
        { "Left", "moveLeft", "Move HUD left" },
        { "Right", "moveRight", "Move HUD right" },
        { "Up", "moveUp", "Move HUD up" },
        { "Down", "moveDown", "Move HUD down" },
      }) do
        hl.bind("SUPER + " .. b[1], hl.dsp.global("hud:" .. b[2]), { description = "hud:" .. b[2] .. " " .. b[3] })
      end
    '';
    systemd = {
      enable = true;
    };
  };

  home.packages = [
    # clutch HUD: start it from the app launcher (`clutch`); it is not autostarted.
    clutch.packages.${pkgs.stdenv.hostPlatform.system}.clutch
    pkgs.nnn # mainMod + n
    pkgs.dex # XDG autostart
    pkgs.brightnessctl # brightness keys (+ Glow on laptops)
  ];

  # Polkit authentication agent (password dialog for polkit prompts, e.g. fprintd-enroll,
  # apps asking for admin rights). Without one, polkit actions that need auth just fail.
  services.hyprpolkitagent.enable = true;

  # clutch has no desktop entry of its own: add one, with its icon in the hicolor theme,
  # so the launcher (pinned in launcher.json) shows it with the icon.
  xdg.dataFile."icons/hicolor/scalable/apps/clutch.svg".source = ./clutch.svg;
  xdg.desktopEntries.clutch = {
    name = "Clutch";
    comment = "Overlay HUD";
    exec = "clutch";
    icon = "clutch";
    terminal = false;
    categories = [ "Utility" ];
  };
}
