hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )
hl.unbind("SUPER + O")
hl.bind("SUPER + O", function()
  hl.plugin.scrolloverview.overview("toggle all")
end)

hl.unbind("SUPER + SHIFT + Left")
hl.unbind("SUPER + SHIFT + Right")

hl.bind("SUPER + SHIFT + Left",  hl.dsp.layout("swapcol l"))
hl.bind("SUPER + SHIFT + Right", hl.dsp.layout("swapcol r"))

-- mover-entre-monitores ------------------------------------------------------
-- SUPER+ALT+←/→ manda la ventana a la pantalla de al lado. SUPER+SHIFT+←/→ se
-- queda con `swapcol`, que reordena columnas dentro del workspace.
--
-- NO se usa `window.move({direction})`, que sería lo obvio: ése sólo cruza de
-- monitor si la ventana YA está en la columna del borde de ese lado. Desde
-- cualquier otra posición se limita a moverla dentro de la cinta, y como esta
-- tecla debe funcionar mirando donde mires, no sirve.
--
-- En su lugar se manda al WORKSPACE ACTIVO del monitor contiguo, que no depende
-- de dónde esté la ventana. El foco viaja solo: `follow` vale true por defecto.
local function mover_a_monitor(dir)
    local m = hl.get_active_monitor()
    local w = hl.get_active_window()
    if not m or not w then return end

    local destino = nil
    for _, o in ipairs(hl.get_monitors() or {}) do
        if o.name ~= m.name then
            local al_lado
            if dir == "l" then al_lado = o.x < m.x else al_lado = o.x > m.x end
            -- el más cercano en esa dirección, por si algún día hay tres
            if al_lado and (destino == nil or math.abs(o.x - m.x) < math.abs(destino.x - m.x)) then
                destino = o
            end
        end
    end
    if destino == nil then return end          -- no hay pantalla en esa dirección

    local ws = destino.active_workspace and destino.active_workspace.id
    if ws == nil then return end

    local addr = w.address
    hl.dispatch(hl.dsp.window.move({ workspace = tostring(ws) }))

    -- Hyprland la añade SIEMPRE al final (derecha) de la cinta de destino,
    -- venga del lado que venga. Yendo a la izquierda eso ya es correcto —entra
    -- por su borde derecho, el contiguo—, pero yendo a la derecha aparece en el
    -- extremo opuesto al que venía.
    --
    -- Se camina hacia el frente con `swapcol l`, un paso por vuelta, hasta que
    -- deja de haber ninguna columna a su izquierda. No existe atajo de un solo
    -- paso: `move <n>` desplaza la VISTA y no reordena, `promote` sólo saca la
    -- ventana a una columna propia, y `swapcol r` sobre la última ENVUELVE
    -- intercambiándola con la primera, que se iría al extremo contrario.
    -- El tope de vueltas evita quedarse colgado si algo no converge.
    if dir == "r" then
        for _ = 1, 12 do
            local mia, minx = nil, nil
            for _, o in ipairs(hl.get_windows() or {}) do
                if o.mapped and not o.floating and o.monitor
                   and o.monitor.name == destino.name
                   and o.workspace and o.workspace.id == ws then
                    local x = o.at.x
                    if minx == nil or x < minx then minx = x end
                    if o.address == addr then mia = x end
                end
            end
            if mia == nil or minx == nil or mia <= minx then break end
            hl.dispatch(hl.dsp.layout("swapcol l"))
        end
    end
end

hl.bind("SUPER + ALT + Left",  function() mover_a_monitor("l") end,
    { description = "Window: Move to monitor left" })
hl.bind("SUPER + ALT + Right", function() mover_a_monitor("r") end,
    { description = "Window: Move to monitor right" })
-- fin -- mover-entre-monitores ------------------------------------------------

hl.unbind("SUPER + BracketLeft")
hl.unbind("SUPER + BracketRight")

hl.bind("SUPER + BracketLeft",  hl.dsp.layout("consume_or_expel prev"))
hl.bind("SUPER + BracketRight", hl.dsp.layout("consume_or_expel next"))

-- sidebar-plan-b ------------------------------------------------------
-- El sidebar izquierdo solo tiene IA, traductor y anime, y los
-- tres estan desactivados: abria un placeholder vacio.
-- SUPER+ALT+A (detach) se deja sin tocar como via de entrada.
hl.unbind("SUPER + A")
hl.unbind("SUPER + B")

-- Libres para lo que quieras, por ejemplo:
--   hl.bind("SUPER + A", hl.dsp.exec_cmd("..."), { description = "App: ..." })
-- fin -- sidebar-plan-b --------------------------------------------------

-- Captura de región al estilo ShareX ------------------------------------------
-- El mismo capturador que ya tenía end-4 en SUPER+SHIFT+S; esto solo añade un
-- segundo atajo, no lo mueve.
--
-- OJO CON EL CHOQUE: en kitty y alacritty `Ctrl+Shift+C` es COPIAR, y un bind
-- global de Hyprland gana sobre la aplicación. Con esto puesto, dejas de poder
-- copiar con el teclado en la terminal; hay que usar el ratón o cambiar el
-- atajo de copia en kitty.conf. Se pone así a petición, sabiendo el precio.
--
-- Para quitarlo: borrar estas líneas y `hyprctl reload`.
hl.bind("CTRL + SHIFT + C", hl.dsp.global("quickshell:regionScreenshot"),
    { description = "Utilities: Screen snip (estilo ShareX)" })

-- reset-window-size -----------------------------------------------------------
-- SUPER+SHIFT+D puts every tiled window of the workspace back to the size the
-- scrolling layout gives it by default, to undo a resize (SUPER + right-drag;
-- resizing by dragging a border is off, see custom/general.lua).
--
-- Two things are restored:
--   * every column width -> scrolling:column_width (`colresize all`);
--   * the heights of the windows stacked in a column -> equal shares, which is
--     what the layout gives them when they are added.
--
-- There is no layout message for the heights and Lua cannot read their
-- shares, so they are rebuilt from the geometry: a window is its share of the
-- column minus gaps_in on each side that touches another window and minus the
-- border all around. Each edge between two windows is then moved to k/n of the
-- column with a relative `window.resize` (x = 0). With no corner given, that
-- resize moves the TOP edge of every window but the first, and the BOTTOM edge
-- of the first one.
--
-- Hyprland 0.56.2 limits that make a column keep its heights, always reported
-- with a notification:
--   * any resize of a column that sticks out past the right edge of the screen
--     also shrinks it to fit (to nothing when fully off-screen), so those are
--     skipped: scroll to them and press again;
--   * a window at the minimum height (10 % of the column) cannot be grown
--     through its top edge; dragging that edge up a little unblocks it.
-- Nothing is done while a window of the workspace is fullscreen or maximized,
-- focused or not: in this layout both widen the column and put the saved
-- width back on leaving, and `colresize all` would leave the window flagged
-- as maximized at half width, which traps the focus in it until SUPER+D.
-- Columns holding a group (tab bar) are left alone: the bar breaks the
-- geometry model. Floating windows have no default size.

local RESET_TOLERANCE = 2 -- px; the geometry Lua sees is rounded to whole pixels

local function reset_notify(lines)
    local body = table.concat(lines, "\n"):gsub("'", "'\\''")
    hl.exec_cmd("notify-send -a Hyprland 'Default window size' '" .. body .. "'")
end

local function resize_height(win, dy)
    hl.dispatch(hl.dsp.window.resize({ x = 0, y = dy, relative = true, window = win }))
end

-- How far each edge of a stacked column sits below where it belongs (edge k is
-- the one under window k). nil when the gaps between the windows are not the
-- configured ones (a rule, a decoration), so the model cannot be trusted.
local function column_edges(wins, g)
    for i = 2, #wins do
        local gap = wins[i].at.y - (wins[i - 1].at.y + wins[i - 1].size.y)
        if math.abs(gap - g.between) > 1 then return nil end
    end
    local top = wins[1].at.y - g.border
    local last = wins[#wins]
    local height = last.at.y + last.size.y + g.border - top
    local edges = {}
    for k = 1, #wins - 1 do
        edges[k] = (wins[k + 1].at.y - g.gap_top - g.border) - (top + height * k / #wins)
    end
    return edges
end

local function edges_off(edges)
    for _, e in ipairs(edges) do
        if math.abs(e) >= RESET_TOLERANCE then return true end
    end
    return false
end

local function total_off(edges)
    local total = 0
    for _, e in ipairs(edges) do total = total + math.abs(e) end
    return total
end

-- Edges are independent (moving one leaves the rest in place), so each pass
-- moves all of them; a pass only falls short when the layout clamps a move.
-- Returns "ok", "stuck" (no progress) or "mismatch" (see column_edges).
local function even_out_column(wins, g)
    local edges = column_edges(wins, g)
    for _ = 1, 4 * #wins do
        if not edges then return "mismatch" end
        if not edges_off(edges) then return "ok" end
        local before = total_off(edges)
        for k, e in ipairs(edges) do
            if math.abs(e) >= RESET_TOLERANCE then
                if k == 1 then
                    resize_height(wins[1], -e)
                else
                    resize_height(wins[k + 1], e)
                end
            end
        end
        edges = column_edges(wins, g)
        if edges and total_off(edges) > before - 1 then return "stuck" end
    end
    if edges and not edges_off(edges) then return "ok" end
    return edges and "stuck" or "mismatch"
end

local function reset_window_sizes()
    local active = hl.get_active_window()
    if not active or active.floating or not active.layout or active.layout.name ~= "scrolling" then
        reset_notify({ "Focus a tiled window first (floating ones have no default size)." })
        return
    end
    local ws = active.workspace

    -- columns of the workspace by index, top window first
    local columns, ncols, min_y, fullscreen = {}, 0, nil, false
    for _, win in ipairs(hl.get_windows() or {}) do
        if win.mapped and win.workspace and win.workspace.id == ws.id then
            -- per window: ws.has_fullscreen goes false once the focus leaves
            -- a maximized window, which keeps its flag and its 1.0 column
            if win.fullscreen ~= 0 then fullscreen = true end
            local lay = not win.floating and win.layout
            if lay and lay.column then
                columns[lay.column.index] = lay.column.windows
                ncols = math.max(ncols, lay.column.index + 1)
                if min_y == nil or win.at.y < min_y then min_y = win.at.y end
            end
        end
    end
    if fullscreen then
        reset_notify({ "Leave fullscreen or maximize first (SUPER+F / SUPER+D)." })
        return
    end

    local border = hl.get_config("general:border_size")
    local gaps_in = hl.get_config("general:gaps_in")
    local g = {
        border = border,
        gap_top = gaps_in.top,
        between = gaps_in.bottom + gaps_in.top + 2 * border,
    }

    -- stacked columns whose heights are not the default ones
    local off = {}
    for index, wins in pairs(columns) do
        local grouped = false
        for _, win in ipairs(wins) do
            if win.group then grouped = true end
        end
        if #wins > 1 and not grouped then
            local edges = column_edges(wins, g)
            if not edges or edges_off(edges) then off[index] = wins end
        end
    end

    local problems = {}
    if next(off) ~= nil then
        if hl.get_config("scrolling:direction") ~= "right" then
            problems[#problems + 1] = "Heights are only restored with scrolling:direction = right."
        else
            -- right edge of the visible area; a workspace rule can change
            -- gaps_out (end-4 gives the scratchpad 30), and the top gap is
            -- measurable, so it stands in for the right one when they differ
            local mon = active.monitor
            local turned = mon.transform % 2 == 1
            local mon_w = (turned and mon.height or mon.width) / mon.scale
            local gaps_out = hl.get_config("general:gaps_out")
            local top_gap = min_y - border - (mon.y + mon.reserved.top)
            local right_gap = math.abs(top_gap - gaps_out.top) <= 1 and gaps_out.right or top_gap
            local view_right = mon.x + mon_w - mon.reserved.right - right_gap

            local sticking_out, stuck, mismatch = 0, 0, 0
            for index, wins in pairs(off) do
                local first = wins[1]
                local right = first.at.x + first.size.x + border
                    + (index + 1 < ncols and gaps_in.right or 0)
                if right > view_right + 1 then
                    sticking_out = sticking_out + 1
                else
                    local result = even_out_column(wins, g)
                    if result == "stuck" then stuck = stuck + 1 end
                    if result == "mismatch" then mismatch = mismatch + 1 end
                end
            end
            if sticking_out > 0 then
                problems[#problems + 1] = string.format(
                    "%d stacked column(s) past the right edge kept their heights: scroll to them and press again.",
                    sticking_out)
            end
            if stuck > 0 then
                problems[#problems + 1] = string.format(
                    "%d column(s) not evened out: a window is at its minimum height. Drag its top edge up a little and press again.",
                    stuck)
            end
            if mismatch > 0 then
                problems[#problems + 1] = string.format(
                    "%d column(s) left as they were: their gaps or borders differ from the config.",
                    mismatch)
            end
        end
    end

    local width = hl.get_config("scrolling:column_width")
    hl.dispatch(hl.dsp.layout("colresize all " .. width))
    -- `all` does not move the view; this brings the focused column into sight
    hl.dispatch(hl.dsp.layout("colresize " .. width))

    if #problems > 0 then reset_notify(problems) end
end

hl.bind("SUPER + SHIFT + D", reset_window_sizes,
    { description = "Window: Reset sizes on the workspace to default" })
-- end -- reset-window-size ----------------------------------------------------

-- super-solo-abre-busqueda ---------------------------------------------------
-- Upstream binds SUPER_L/SUPER_R to quickshell's `searchToggleRelease` global.
-- Quickshell's GlobalShortcut fires onReleased even when another key was
-- pressed while Super was held, so Super+1, Super+Tab... also opened search.
-- The old .conf cancelled it with a `catchall` bind, which Hyprland now only
-- allows inside submaps. Instead, let Hyprland decide: a `release` bind is
-- dropped when another key was pressed in between. Same fix as end-4 upstream
-- (dots-hyprland #3726); drop this block once the local copy has it.
hl.unbind("SUPER + SUPER_L")
hl.unbind("SUPER + SUPER_R")
local qsSearchToggle = hl.dsp.exec_cmd("qs -c $qsConfig ipc call search toggle || pkill fuzzel || fuzzel")
hl.bind("SUPER + SUPER_L", qsSearchToggle, { release = true, description = "Shell: Toggle search" })
hl.bind("SUPER + SUPER_R", qsSearchToggle, { release = true })
