-- NoirLootUp 0.30.34
-- Small, careful change to the loot roll window (Need/Greed) in WoW Forever.
-- It never rolls automatically. It changes size, appearance and position,
-- adds counters, a settings panel and fictional test rolls. The optional
-- own button row (0.15.0) calls RollOnLoot only when the player clicks
-- it - exactly like the game's own buttons. The level-up banner (0.16.0)
-- only celebrates: a gothic jingle and the frame with the new level.

local ADDON_NAME = ...
-- Hardcoded on purpose: GetAddOnMetadata returned nothing on
-- Martin's client (the debug showed "ver=?", 2026-12-22).
local ADDON_VERSION = "0.30.34"

local defaults = {
    scale = 1.0,
    border = true,
    locked = true,
    ownButtons = true,
    levelUp = true,
    bannerLocked = true,
    bannerPos = nil, -- { point, relPoint, x, y } for the level-up banner
    pos = nil, -- { point, relPoint, x, y } for GroupLootFrame1
    minimapAngle = 205, -- degrees, position of the minimap button
    showMinimapButton = true, -- 0.30.34: can be hidden in the options
    collectDebug = false, -- developer: debug windows land HERE
}

-- Chat output is OFF by default (0.19.8, Martin): every menu
-- button used to drop a line into the chat (test window on/off,
-- position saved, style set ...) - he wants all of that gone.
-- Only /nlf debug, which he explicitly asks for, may print:
-- the debug branch sets DEBUG_OUT while it runs.
local DEBUG_OUT = false
local DEBUG_SINK = nil
local function Print(msg)
    if not DEBUG_OUT then return end
    if DEBUG_SINK then
        DEBUG_SINK[#DEBUG_SINK + 1] = msg
        return
    end
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff9d4eddNoirLootUp:|r " .. msg)
    end
end

-- 0.27.4 (Martin): the debug output opens in its own small
-- window with a close X instead of filling the chat - he
-- watches the colleague's stream and screenshots the window;
-- the colleague just clicks it away afterwards.
-- 0.28.2 (Martin): one window PER SENDER, the sender's name in
-- class colour in the title, and the windows tile side by
-- side (first left, next right, then the row below) instead
-- of overwriting each other in a single window.
local debugFrames = {}
local debugSlotCount = 0
local function ClassColorCode(classToken, unit)
    local c = classToken and RAID_CLASS_COLORS
        and RAID_CLASS_COLORS[classToken] or nil
    if not c and unit and UnitClass then
        local _, tok = UnitClass(unit)
        c = tok and RAID_CLASS_COLORS
            and RAID_CLASS_COLORS[tok] or nil
    end
    if not c then return nil end
    return string.format("|cff%02x%02x%02x",
        math.floor((c.r or 1) * 255 + 0.5),
        math.floor((c.g or 1) * 255 + 0.5),
        math.floor((c.b or 1) * 255 + 0.5))
end
local function FindUnitByName(name)
    if not name or not UnitName then return nil end
    if UnitName("player") == name then return "player" end
    for i = 1, 4 do
        local u = "party" .. i
        if UnitName(u) == name then return u end
    end
    for i = 1, 40 do
        local u = "raid" .. i
        if UnitName(u) == name then return u end
    end
    return nil
end
local function GetDebugWindow(key)
    local f = debugFrames[key]
    if f then return f end
    f = CreateFrame("Frame", nil, UIParent)
    f:SetWidth(500)
    f:SetFrameStrata("DIALOG")
    -- No SetBackdrop: it is nil on this client (0.27.4 crashed
    -- on it live, 2026-12-22). And no numeric SetTexture
    -- either: 0.27.5 rendered nothing with it. The pattern
    -- the rest of the addon uses on this client is a texture
    -- plus SetColorTexture - copied from the panel code.
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then
        bg:SetColorTexture(0, 0, 0, 0.92)
    end
    f:SetMovable(true)
    -- 0.27.8 (Martin): the window must bump against the
    -- screen edges instead of sliding off them.
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing() end)
    local title = f:CreateFontString(nil, "OVERLAY",
        "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    title:SetText("NoirLootUp Debug")
    f.NoirTitle = title
    local close = CreateFrame("Button", nil, f)
    close:SetWidth(22)
    close:SetHeight(22)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    local ct = close:CreateFontString(nil, "OVERLAY",
        "GameFontNormal")
    ct:SetPoint("CENTER", close, "CENTER", 0, 0)
    ct:SetText("X")
    close:SetScript("OnClick", function() f:Hide() end)
    local body = f:CreateFontString(nil, "OVERLAY",
        "GameFontHighlight")
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -32)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    -- 0.29.2 (Martin): long lines must WRAP downwards inside
    -- the window instead of sliding out of the frame - so the
    -- body gets a fixed width and word wrap.
    body:SetWidth(476)
    if body.SetWordWrap then body:SetWordWrap(true) end
    f.NoirBody = body
    -- Tile the windows: two per row, first left, next right.
    local slot = debugSlotCount
    debugSlotCount = debugSlotCount + 1
    local col = slot % 2
    local row = math.floor(slot / 2)
    f:SetPoint("CENTER", UIParent, "CENTER",
        -260 + col * 520, 120 - row * 170)
    debugFrames[key] = f
    return f
end
local function ShowDebugWindow(lines, senderName, classToken)
    if not CreateFrame then return end
    local name = senderName
        or (UnitName and UnitName("player")) or "?"
    local f = GetDebugWindow(name)
    local code = ClassColorCode(
        (classToken and classToken ~= "") and classToken or nil,
        FindUnitByName(name))
    if code then
        f.NoirTitle:SetText("NoirLootUp Debug: " ..
            code .. name .. "|r")
    else
        f.NoirTitle:SetText("NoirLootUp Debug: " .. name)
    end
    f.NoirBody:SetText(table.concat(lines, "\n"))
    -- Height follows the WRAPPED text: measure the real
    -- string height, else estimate at ~62 chars per line.
    local okH, bh = pcall(function()
        return f.NoirBody:GetStringHeight() end)
    if okH and bh and bh > 0 then
        f:SetHeight(44 + bh)
    else
        local visual = 0
        for _, l in ipairs(lines) do
            visual = visual + math.max(1, math.ceil(#l / 62))
        end
        f:SetHeight(44 + visual * 15)
    end
    f:Show()
end

-- 0.28.0 (Martin's idea): addons in a group talk to each other.
-- Whoever presses debug while grouped sends his values over
-- the hidden addon channel instead of opening a window; the
-- window pops up on the collector client (0.28.1: Martin is
-- the developer - a "collect debug" option decides who sees
-- incoming windows, and his own debug always stays local).
-- Solo, the window opens locally as before. One short
-- message, well under the 255-char addon limit:
-- 1;style;own;border;scale;eff;set;use;sizes;pos;class
-- sizes = per captured window "owxoh>nwxnh" joined by "/",
-- pos = "idx:y" pairs joined by ",".
local DBG_PREFIX = "NoirLootUpDbg"
local function SplitBy(s, ch)
    local out, pos = {}, 1
    while true do
        local i = string.find(s, ch, pos, true)
        if not i then out[#out + 1] = string.sub(s, pos) break end
        out[#out + 1] = string.sub(s, pos, i - 1)
        pos = i + 1
    end
    return out
end
local function TrySendDebug(payload)
    local inRaid = (IsInRaid and IsInRaid())
        or (GetNumRaidMembers and GetNumRaidMembers() > 0)
    local inGroup = inRaid or (IsInGroup and IsInGroup())
        or (GetNumPartyMembers and GetNumPartyMembers() > 0)
    if not inGroup then return false end
    local sendFn = (C_ChatInfo and C_ChatInfo.SendAddonMessage)
        or SendAddonMessage
    if not sendFn then return false end
    -- 0.29.0: the debug outgrew the 255-char addon limit, so
    -- the payload travels in numbered chunks of 180 chars
    -- ("i/n#chunk"); the receiver reassembles it per sender.
    local channel = inRaid and "RAID" or "PARTY"
    local total = math.ceil(#payload / 180)
    if total < 1 then total = 1 end
    for i = 1, total do
        local chunk = string.sub(payload, (i - 1) * 180 + 1,
            i * 180)
        local ok = pcall(sendFn, DBG_PREFIX,
            i .. "/" .. total .. "#" .. chunk, channel)
        if not ok then return false end
    end
    return true
end
local function ReceiveDebugData(text, sender)
    local p = SplitBy(text, ";")
    if p[1] ~= "1" and p[1] ~= "2" then return end
    local function onoff(v) return v == "1" and "on" or "off" end
    local lines = {}
    lines[#lines + 1] = "Debug: style=" .. (p[2] or "?") ..
        " ownButtons=" .. onoff(p[3]) ..
        " border=" .. onoff(p[4]) ..
        " scale=" .. (p[5] or "?")
    lines[#lines + 1] = "Env: uiScale=" .. (p[6] or "?") ..
        " set=" .. (p[7] or "?") .. " use=" .. (p[8] or "?")
    local sizeLine = "Size: -"
    if p[9] and p[9] ~= "-" then
        local segs = SplitBy(p[9], "/")
        local function fmt(seg)
            local ow, oh, nw, nh =
                string.match(seg, "^(%d+)x(%d+)>(%d+)x(%d+)$")
            if not ow then return seg end
            return "orig " .. ow .. "x" .. oh ..
                " now " .. nw .. "x" .. nh
        end
        local allSame = true
        for i = 2, #segs do
            if segs[i] ~= segs[1] then allSame = false break end
        end
        if allSame then
            sizeLine = "Size: " .. fmt(segs[1])
        else
            local parts = {}
            for i = 1, #segs do parts[#parts + 1] = fmt(segs[i]) end
            sizeLine = "Size: " .. table.concat(parts, " | ")
        end
    end
    lines[#lines + 1] = sizeLine
    if p[10] and p[10] ~= "-" then
        local parts = {}
        for _, pair in ipairs(SplitBy(p[10], ",")) do
            local kv = SplitBy(pair, ":")
            if kv[1] and kv[2] then
                local s = kv[1] .. " y=" .. kv[2]
                if kv[3] and kv[3] ~= "" and kv[3] ~= kv[2] then
                    s = s .. " b=" .. kv[3]
                end
                if kv[4] and kv[4] ~= "" then
                    s = s .. " @" .. kv[4]
                end
                parts[#parts + 1] = s
            end
        end
        if #parts > 0 then
            lines[#lines + 1] = "Pos: " .. table.concat(parts, "  ")
        end
    end
    -- Format version 2 (0.29.0): the deep green-border data.
    if p[1] == "2" then
        if p[12] and p[12] ~= "" then
            lines[1] = lines[1] .. " ver=" .. p[12]
        end
        local function wrap(label, entries)
            local line = {}
            for i, e in ipairs(entries) do
                line[#line + 1] = e
                if #line == 4 or i == #entries then
                    lines[#lines + 1] = label .. ": " ..
                        table.concat(line, ", ")
                    label = label .. "+"
                    line = {}
                end
            end
            if #entries == 0 then
                lines[#lines + 1] = label .. ": -"
            end
        end
        if p[13] and p[13] ~= "" then
            local w = SplitBy(p[13], ",")
            lines[#lines + 1] = "Win1: lvl=" .. (w[1] or "?") ..
                " strata=" .. (w[2] or "?") ..
                " eff=" .. (w[3] or "?")
        end
        if p[14] and p[14] ~= "" then
            local a = SplitBy(p[14], ",")
            lines[#lines + 1] = "Art1: hold=" .. (a[1] or "?") ..
                "x" .. (a[2] or "?") ..
                " lvl=" .. (a[3] or "?") ..
                " art=" .. (a[4] or "?") .. "x" .. (a[5] or "?") ..
                " acc=" .. (a[6] or "?") .. "x" .. (a[7] or "?") ..
                " rgb=" .. (a[8] or "?") .. "," .. (a[9] or "?") ..
                "," .. (a[10] or "?") ..
                " q=" .. (a[11] or "-")
        end
        if p[15] and p[15] ~= "" then
            local entries = {}
            for _, e in ipairs(SplitBy(p[15], "~")) do
                local f = SplitBy(e, ":")
                if f[1] then
                    entries[#entries + 1] = f[1] .. " " ..
                        (f[2] or "?") ..
                        (f[3] == "0" and " (off)" or "")
                end
            end
            wrap("Kids1", entries)
        end
        if p[16] and p[16] ~= "" then
            local entries = {}
            for _, e in ipairs(SplitBy(p[16], "~")) do
                local f = SplitBy(e, ":")
                if f[1] then
                    entries[#entries + 1] = f[1] .. " " ..
                        (f[2] or "?") .. " " .. (f[3] or "") ..
                        (f[4] == "0" and " (off)" or "")
                end
            end
            wrap("Tex1", entries)
        end
        if p[17] and p[17] ~= "" then
            local t = SplitBy(p[17], ",")
            lines[#lines + 1] = "Tim1: sh=" .. (t[1] or "?") ..
                " al=" .. (t[2] or "?") ..
                " lvl=" .. (t[3] or "?") ..
                " val=" .. (t[4] or "?") .. "/" .. (t[5] or "?") ..
                "/" .. (t[6] or "?") ..
                " tex=" .. (t[7] or "?") .. "/" .. (t[8] or "?") ..
                "/" .. (t[9] or "?") .. "/" .. (t[10] or "?") ..
                " pt=" .. (t[11] or "?")
        end
        if p[18] and p[18] ~= "" then
            local b = SplitBy(p[18], "~")
            lines[#lines + 1] = "Btn1: n=" .. (b[1] or "-") ..
                " g=" .. (b[2] or "-") .. " p=" .. (b[3] or "-")
        end
    end
    local short = sender and string.match(sender, "^[^%-]+")
        or sender
    ShowDebugWindow(lines, short or "?", p[11])
end
local dbgBuffers = {}
local function HandleDebugChannel(text, sender)
    local idx, total, chunk =
        string.match(text, "^(%d+)/(%d+)#(.*)$")
    if idx then
        idx, total = tonumber(idx), tonumber(total)
        local key = sender or "?"
        if idx == 1 then
            dbgBuffers[key] = chunk
        elseif dbgBuffers[key] then
            dbgBuffers[key] = dbgBuffers[key] .. chunk
        else
            return
        end
        if idx == total then
            local full = dbgBuffers[key]
            dbgBuffers[key] = nil
            ReceiveDebugData(full, sender)
        end
        return
    end
    -- Senders up to 0.28.2: one raw, unchunked message.
    ReceiveDebugData(text, sender)
end
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, DBG_PREFIX)
elseif RegisterAddonMessagePrefix then
    pcall(RegisterAddonMessagePrefix, DBG_PREFIX)
end

-- ---------- Localization ----------
-- The addon follows the client language (GetLocale), as Martin
-- wished: German on his client, Spanish/English elsewhere.
-- Counting loot choices already worked in every language (the
-- patterns come from the client's own LOOT_ROLL_* strings); now
-- the menu, buttons and chat feedback follow too. deDE and esES
-- are translated, everything else falls back to English. Quality
-- names come from the client's own ITEM_QUALITY*_DESC globals
-- (see QualityName below), so they are always in client language.
local CLIENT_LOCALE = (GetLocale and GetLocale()) or "enUS"

local TEXTS = {
    enUS = {
        subtitle = "Dark gothic frame for the loot roll window and a level-up banner.",
        gothicFrame = "Gothic Frame: ", on = "ON", off = "OFF",
        position = "Position: ", locked = "LOCKED", unlocked = "UNLOCKED",
        windowSize = "Window size: ",
        frameStyle = "Frame Style: ", stackGap = "Window Spacing: ", thin = "(thin)", wide = "(wide)",
        slimFrame = "SLIM - thin frame", fullFrame = "FULL - wide frame",
        resetPosition = "Reset Position",
        ownButtons = "Own Buttons: ",
        ownButtonsOn = "Own button row on: the game's buttons are hidden, ours roll only when YOU click them.",
        ownButtonsOff = "Own button row off: the game's own buttons are used.",
        levelUp = "Level-Up Banner: ",
        levelUpOn = "Level-up banner on.", levelUpOff = "Level-up banner off.",
        levelTestA = "Test: Glide",
        levelClassTest = "Level-up test: class colours (temporary)",
        levelTestB = "Test: Flipbook",
        levelCongrats = "Your dark journey moves forward.",
        levelCongratsWord = "Congratulations",
        testRollLabel = "Test Roll - click to open, click again to close:",
        hint = "Tip: Set Position to UNLOCKED, open the test roll, drag it where you want it,\nthen set Position back to LOCKED. /nlf options opens this panel directly.",
        testSub = "Fictional test loot - no real roll",
        itemName = "Amethyst of Darkness",
        need = "Need", greed = "Greed", pass = "Pass",
        loaded = "loaded. Settings: Options > Interface > AddOns > NoirLootUp",
        posSaved = "Position saved. Lock it again in Options > AddOns > NoirLootUp.",
        posTaken = "Position taken from test window and saved.",
        testPassed = "Test roll: passed.",
        testRolled = "Test roll (%s): %d / 100",
        testExpired = "Test roll expired (%s).",
        testOpened = "Test roll opened (%s). It is fictional - no group, no real loot.",
        posLockedHint = "Position is locked. Unlock it in the options to drag the window.",
        posLocked = "Position locked.",
        posUnlocked = "Position unlocked.",
        posUnlockedDrag = "Position unlocked. Drag the roll window (or the test window) to move it.",
        styleSet = "Frame style: %s. Open the test roll to see it.",
        styleSimple = "Frame style: %s.",
        posReset = "Position reset. The lowered default position will be used.",
        frameOn = "Gothic frame on.", frameOff = "Gothic frame off.",
        scaleSet = "Scale set to %s.",
        scaleRange = "Please use a scale between 0.6 and 2.0, e.g. /noirloot scale 1.0",
        resetDefaults = "Reset to defaults.",
        commands = "Commands: /noirloot options, /noirloot test, /noirloot frame on|off, /noirloot buttons on|off, /noirloot levelup on|off, /noirloot minimap on|off, /noirloot scale 1.0, /noirloot lock|unlock, /noirloot reset",
        status = "Scale %s, gothic frame %s, locked %s, loot roll windows found: %s",
        yes = "yes", no = "no",
        sectionLoot = "Loot Window",
        sectionDebug = "Debug",
        sectionLevel = "Level-Up",
        optGothic = "Gothic frame",
        optButtons = "Own buttons",
        optLock = "Lock position",
        optCollect = "Collect debug windows here",
        showMinimap = "Show minimap button",
        minimapOn = "Minimap button on.", minimapOff = "Minimap button off.",
        optBanner = "Show banner",
        optBannerReset = "Reset banner position",
        bannerPosSaved = "Banner position saved.",
        bannerPosReset = "Banner position reset to the standard point at the top.",
        bannerDragHint = "Banner position unlocked: drag the banner where you want it, then lock the position again.",
    },
    deDE = {
        subtitle = "Dunkler Gothic-Rahmen für das Würfelfenster und ein Level-Up-Banner.",
        gothicFrame = "Gothic-Rahmen: ", on = "AN", off = "AUS",
        position = "Position: ", locked = "GESPERRT", unlocked = "ENTSPERRT",
        windowSize = "Fenstergröße: ",
        frameStyle = "Rahmenstil: ", stackGap = "Fenster-Abstand: ", thin = "(schmal)", wide = "(breit)",
        slimFrame = "SLIM - schmaler Rahmen", fullFrame = "FULL - breiter Rahmen",
        resetPosition = "Position zurücksetzen",
        ownButtons = "Eigene Buttons: ",
        ownButtonsOn = "Eigene Button-Reihe an: Die Buttons des Spiels sind versteckt, unsere würfeln nur, wenn DU sie anklickst.",
        ownButtonsOff = "Eigene Button-Reihe aus: Es gelten die Buttons des Spiels.",
        levelUp = "Level-Up-Anzeige: ",
        levelUpOn = "Level-Up-Anzeige an.", levelUpOff = "Level-Up-Anzeige aus.",
        levelTestA = "Test: Gleiten",
        levelClassTest = "Level-Up-Test: Klassenfarben (vorübergehend)",
        levelTestB = "Test: Daumenkino",
        levelCongrats = "Deine dunkle Reise schreitet voran.",
        levelCongratsWord = "Gratulation",
        testRollLabel = "Testwurf - klicken zum Öffnen, erneut klicken zum Schließen:",
        hint = "Tipp: Position auf ENTSPERRT stellen, Testwurf öffnen, Fenster an die gewünschte Stelle ziehen,\ndann Position wieder auf GESPERRT stellen. /nlf options öffnet dieses Menü direkt.",
        testSub = "Ausgedachte Testbeute - kein echter Wurf",
        itemName = "Amethyst der Dunkelheit",
        need = "Bedarf", greed = "Gier", pass = "Passen",
        loaded = "geladen. Einstellungen: Optionen > Interface > AddOns > NoirLootUp",
        posSaved = "Position gespeichert. Sperre sie wieder unter Optionen > AddOns > NoirLootUp.",
        posTaken = "Position vom Testfenster übernommen und gespeichert.",
        testPassed = "Testwurf: gepasst.",
        testRolled = "Testwurf (%s): %d / 100",
        testExpired = "Testwurf abgelaufen (%s).",
        testOpened = "Testwurf geöffnet (%s). Er ist ausgedacht - keine Gruppe, kein echter Loot.",
        posLockedHint = "Die Position ist gesperrt. Entsperre sie in den Optionen, um das Fenster zu ziehen.",
        posLocked = "Position gesperrt.",
        posUnlocked = "Position entsperrt.",
        posUnlockedDrag = "Position entsperrt. Ziehe das Wuerfelfenster (oder das Testfenster), um es zu verschieben.",
        styleSet = "Rahmenstil: %s. Öffne den Testwurf, um ihn zu sehen.",
        styleSimple = "Rahmenstil: %s.",
        posReset = "Position zurückgesetzt. Die abgesenkte Standardposition wird verwendet.",
        frameOn = "Gothic-Rahmen an.", frameOff = "Gothic-Rahmen aus.",
        scaleSet = "Größe gesetzt auf %s.",
        scaleRange = "Bitte eine Größe zwischen 0.6 und 2.0 verwenden, z. B. /noirloot scale 1.0",
        resetDefaults = "Auf Standard zurückgesetzt.",
        commands = "Befehle: /noirloot options, /noirloot test, /noirloot frame on|off, /noirloot buttons on|off, /noirloot levelup on|off, /noirloot minimap on|off, /noirloot scale 1.0, /noirloot lock|unlock, /noirloot reset",
        status = "Größe %s, Gothic-Rahmen %s, gesperrt %s, gefundene Würfelfenster: %s",
        yes = "ja", no = "nein",
        sectionLoot = "Beutefenster",
        sectionDebug = "Debug",
        sectionLevel = "Level-Up",
        optGothic = "Gothic-Rahmen",
        optButtons = "Eigene Buttons",
        optLock = "Position sperren",
        optCollect = "Debug-Fenster hier sammeln",
        showMinimap = "Minimap-Button anzeigen",
        minimapOn = "Minimap-Button an.", minimapOff = "Minimap-Button aus.",
        optBanner = "Banner anzeigen",
        optBannerReset = "Banner-Position zurücksetzen",
        bannerPosSaved = "Banner-Position gespeichert.",
        bannerPosReset = "Banner-Position auf den Standardpunkt oben zurückgesetzt.",
        bannerDragHint = "Banner-Position frei: Ziehe das Banner an die gewünschte Stelle und sperre die Position dann wieder.",
    },
    esES = {
        subtitle = "Marco gótico oscuro para la ventana de botín y un banner de nivel.",
        gothicFrame = "Marco gótico: ", on = "ACTIVADO", off = "DESACTIVADO",
        position = "Posición: ", locked = "BLOQUEADA", unlocked = "DESBLOQUEADA",
        windowSize = "Tamaño de ventana: ",
        frameStyle = "Estilo de marco: ", thin = "(fino)", wide = "(ancho)",
        slimFrame = "SLIM - marco fino", fullFrame = "FULL - marco ancho",
        resetPosition = "Restablecer posición",
        ownButtons = "Botones propios: ",
        ownButtonsOn = "Fila de botones propios activada: los botones del juego se ocultan, los nuestros solo tiran cuando TU haces clic.",
        ownButtonsOff = "Fila de botones propios desactivada: se usan los botones del juego.",
        levelUp = "Subida de nivel: ",
        levelUpOn = "Bandera de subida de nivel activada.", levelUpOff = "Bandera de subida de nivel desactivada.",
        levelTestA = "Test: Deslizar",
        levelClassTest = "Prueba de nivel: colores de clase (temporal)",
        levelTestB = "Test: Fotogramas",
        levelCongrats = "Tu oscuro viaje sigue adelante.",
        levelCongratsWord = "Felicidades",
        testRollLabel = "Tirada de prueba: clic para abrir, clic de nuevo para cerrar:",
        hint = "Consejo: pon Posición en DESBLOQUEADA, abre la tirada de prueba, arrastra la ventana a su sitio,\ny vuelve a poner Posición en BLOQUEADA. /nlf options abre este menú directamente.",
        testSub = "Botín de prueba ficticio - sin tirada real",
        itemName = "Amatista de la Oscuridad",
        need = "Necesidad", greed = "Codicia", pass = "Pasar",
        loaded = "cargado. Ajustes: Opciones > Interfaz > AddOns > NoirLootUp",
        posSaved = "Posición guardada. Bloquéala de nuevo en Opciones > AddOns > NoirLootUp.",
        posTaken = "Posición tomada de la ventana de prueba y guardada.",
        testPassed = "Tirada de prueba: pasaste.",
        testRolled = "Tirada de prueba (%s): %d / 100",
        testExpired = "La tirada de prueba expiró (%s).",
        testOpened = "Tirada de prueba abierta (%s). Es ficticia: sin grupo, sin botín real.",
        posLockedHint = "La posición está bloqueada. Desbloquéala en las opciones para mover la ventana.",
        posLocked = "Posición bloqueada.",
        posUnlocked = "Posición desbloqueada.",
        posUnlockedDrag = "Posición desbloqueada. Arrastra la ventana de botín (o la de prueba) para moverla.",
        styleSet = "Estilo de marco: %s. Abre la tirada de prueba para verlo.",
        styleSimple = "Estilo de marco: %s.",
        posReset = "Posición restablecida. Se usará la posición predeterminada baja.",
        frameOn = "Marco gótico activado.", frameOff = "Marco gótico desactivado.",
        scaleSet = "Tamaño ajustado a %s.",
        scaleRange = "Usa un tamaño entre 0.6 y 2.0, p. ej. /noirloot scale 1.0",
        resetDefaults = "Restablecido a los valores predeterminados.",
        commands = "Comandos: /noirloot options, /noirloot test, /noirloot frame on|off, /noirloot buttons on|off, /noirloot levelup on|off, /noirloot minimap on|off, /noirloot scale 1.0, /noirloot lock|unlock, /noirloot reset",
        status = "Tamaño %s, marco gótico %s, bloqueada %s, ventanas de botín encontradas: %s",
        yes = "sí", no = "no",
        sectionLoot = "Ventana de botín",
        sectionDebug = "Depuración",
        sectionLevel = "Level-Up",
        optGothic = "Marco gótico",
        optButtons = "Botones propios",
        optLock = "Bloquear posición",
        optCollect = "Recoger ventanas de depuración aquí",
        showMinimap = "Mostrar botón del minimapa",
        minimapOn = "Botón del minimapa activado.", minimapOff = "Botón del minimapa desactivado.",
        optBanner = "Mostrar banner",
        optBannerReset = "Restablecer posición del banner",
        bannerPosSaved = "Posición del banner guardada.",
        bannerPosReset = "Posición del banner restablecida al punto estándar de arriba.",
        bannerDragHint = "Posición del banner libre: arrastra el banner donde quieras y vuelve a bloquear la posición.",
    },
    frFR = {
        subtitle = "Cadre gothique sombre pour la fenêtre de butin et une bannière de niveau.",
        gothicFrame = "Cadre gothique : ",
        on = "ACTIVÉ",
        off = "DÉSACTIVÉ",
        position = "Position : ",
        locked = "VERROUILLÉE",
        unlocked = "DÉVERROUILLÉE",
        windowSize = "Taille de la fenêtre : ",
        frameStyle = "Style de cadre : ",
        thin = "(fin)",
        wide = "(large)",
        slimFrame = "SLIM - cadre fin",
        fullFrame = "FULL - cadre large",
        resetPosition = "Réinitialiser la position",
        ownButtons = "Boutons personnalisés : ",
        ownButtonsOn = "Rangée de boutons personnalisés activée : les boutons du jeu sont masqués, les nôtres ne lancent que lorsque VOUS cliquez.",
        ownButtonsOff = "Rangée de boutons personnalisés désactivée : les boutons du jeu sont utilisés.",
        levelUp = "Bannière de niveau : ",
        levelUpOn = "Bannière de niveau activée.",
        levelUpOff = "Bannière de niveau désactivée.",
        levelTestA = "Test : Glissement",
        levelClassTest = "Test de niveau : couleurs de classe (temporaire)",
        levelTestB = "Test : Folioscope",
        levelCongrats = "Votre sombre voyage continue.",
        levelCongratsWord = "Félicitations",
        testRollLabel = "Jet de test - cliquez pour ouvrir, cliquez à nouveau pour fermer :",
        hint = "Astuce : mettez Position sur DÉVERROUILLÉE, ouvrez le jet de test, déplacez la fenêtre où vous voulez,\npuis remettez Position sur VERROUILLÉE. /nlf options ouvre ce panneau directement.",
        testSub = "Butin de test fictif - aucun jet réel",
        itemName = "Améthyste des ténèbres",
        need = "Besoin",
        greed = "Cupidité",
        pass = "Passer",
        loaded = "chargé. Réglages : Options > Interface > AddOns > NoirLootUp",
        posSaved = "Position enregistrée. Reverrouillez-la dans Options > AddOns > NoirLootUp.",
        posTaken = "Position reprise de la fenêtre de test et enregistrée.",
        testPassed = "Jet de test : passé.",
        testRolled = "Jet de test (%s) : %d / 100",
        testExpired = "Jet de test expiré (%s).",
        testOpened = "Jet de test ouvert (%s). Il est fictif : aucun groupe, aucun butin réel.",
        posLockedHint = "La position est verrouillée. Déverrouillez-la dans les options pour déplacer la fenêtre.",
        posLocked = "Position verrouillée.",
        posUnlocked = "Position déverrouillée.",
        posUnlockedDrag = "Position déverrouillée. Faites glisser la fenêtre de butin (ou celle de test) pour la déplacer.",
        styleSet = "Style de cadre : %s. Ouvrez le jet de test pour le voir.",
        styleSimple = "Style de cadre : %s.",
        posReset = "Position réinitialisée. La position par défaut basse sera utilisée.",
        frameOn = "Cadre gothique activé.",
        frameOff = "Cadre gothique désactivé.",
        scaleSet = "Échelle réglée à %s.",
        scaleRange = "Utilisez une échelle entre 0.6 et 2.0, p. ex. /noirloot scale 1.0",
        resetDefaults = "Réinitialisé aux valeurs par défaut.",
        commands = "Commands: /noirloot options, /noirloot test, /noirloot frame on|off, /noirloot buttons on|off, /noirloot levelup on|off, /noirloot minimap on|off, /noirloot scale 1.0, /noirloot lock|unlock, /noirloot reset",
        status = "Échelle %s, cadre gothique %s, verrouillée %s, fenêtres de butin trouvées : %s",
        yes = "oui",
        no = "non",
        sectionLoot = "Fenêtre de butin",
        sectionDebug = "Débogage",
        sectionLevel = "Level-Up",
        optGothic = "Cadre gothique",
        optButtons = "Boutons personnalisés",
        optLock = "Verrouiller la position",
        optCollect = "Collecter les fenêtres de débogage ici",
        showMinimap = "Afficher le bouton de la minicarte",
        minimapOn = "Bouton de la minicarte activé.", minimapOff = "Bouton de la minicarte désactivé.",
        optBanner = "Afficher la bannière",
        optBannerReset = "Réinitialiser la position de la bannière",
        bannerPosSaved = "Position de la bannière enregistrée.",
        bannerPosReset = "Position de la bannière réinitialisée au point standard en haut.",
        bannerDragHint = "Position de la bannière libre : déplace la bannière où tu veux, puis reverrouille la position.",
    },
    itIT = {
        subtitle = "Cornice gotica oscura per la finestra del bottino e un banner di livello.",
        gothicFrame = "Cornice gotica: ",
        on = "ATTIVA",
        off = "DISATTIVA",
        position = "Posizione: ",
        locked = "BLOCCATA",
        unlocked = "SBLOCCATA",
        windowSize = "Dimensione finestra: ",
        frameStyle = "Stile cornice: ",
        thin = "(sottile)",
        wide = "(larga)",
        slimFrame = "SLIM - cornice sottile",
        fullFrame = "FULL - cornice larga",
        resetPosition = "Reimposta posizione",
        ownButtons = "Pulsanti propri: ",
        ownButtonsOn = "Fila di pulsanti propri attiva: i pulsanti del gioco sono nascosti, i nostri tirano solo quando TU li clicchi.",
        ownButtonsOff = "Fila di pulsanti propri disattivata: si usano i pulsanti del gioco.",
        levelUp = "Banner di livello: ",
        levelUpOn = "Banner di livello attivato.",
        levelUpOff = "Banner di livello disattivato.",
        levelTestA = "Test: Scivolata",
        levelClassTest = "Test livello: colori delle classi (temporaneo)",
        levelTestB = "Test: Fotogrammi",
        levelCongrats = "Il tuo oscuro viaggio continua.",
        levelCongratsWord = "Congratulazioni",
        testRollLabel = "Tiro di prova - clicca per aprire, clicca di nuovo per chiudere:",
        hint = "Consiglio: imposta Posizione su SBLOCCATA, apri il tiro di prova, trascina la finestra dove vuoi,\npoi rimetti Posizione su BLOCCATA. /nlf options apre direttamente questo pannello.",
        testSub = "Bottino di prova fittizio - nessun tiro reale",
        itemName = "Ametista dell'Oscurità",
        need = "Bisogno",
        greed = "Avidità",
        pass = "Passo",
        loaded = "caricato. Impostazioni: Opzioni > Interfaccia > AddOn > NoirLootUp",
        posSaved = "Posizione salvata. Bloccala di nuovo in Opzioni > AddOn > NoirLootUp.",
        posTaken = "Posizione presa dalla finestra di prova e salvata.",
        testPassed = "Tiro di prova: passato.",
        testRolled = "Tiro di prova (%s): %d / 100",
        testExpired = "Tiro di prova scaduto (%s).",
        testOpened = "Tiro di prova aperto (%s). È fittizio: nessun gruppo, nessun bottino reale.",
        posLockedHint = "La posizione è bloccata. Sbloccala nelle opzioni per spostare la finestra.",
        posLocked = "Posizione bloccata.",
        posUnlocked = "Posizione sbloccata.",
        posUnlockedDrag = "Posizione sbloccata. Trascina la finestra del bottino (o quella di prova) per spostarla.",
        styleSet = "Stile cornice: %s. Apri il tiro di prova per vederlo.",
        styleSimple = "Stile cornice: %s.",
        posReset = "Posizione reimpostata. Verrà usata la posizione predefinita bassa.",
        frameOn = "Cornice gotica attiva.",
        frameOff = "Cornice gotica disattiva.",
        scaleSet = "Scala impostata a %s.",
        scaleRange = "Usa una scala tra 0.6 e 2.0, es. /noirloot scale 1.0",
        resetDefaults = "Ripristinato ai valori predefiniti.",
        commands = "Commands: /noirloot options, /noirloot test, /noirloot frame on|off, /noirloot buttons on|off, /noirloot levelup on|off, /noirloot minimap on|off, /noirloot scale 1.0, /noirloot lock|unlock, /noirloot reset",
        status = "Scala %s, cornice gotica %s, bloccata %s, finestre del bottino trovate: %s",
        yes = "sì",
        no = "no",
        sectionLoot = "Finestra del bottino",
        sectionDebug = "Debug",
        sectionLevel = "Level-Up",
        optGothic = "Cornice gotica",
        optButtons = "Pulsanti propri",
        optLock = "Blocca posizione",
        optCollect = "Raccogli finestre di debug qui",
        showMinimap = "Mostra pulsante minimappa",
        minimapOn = "Pulsante minimappa attivato.", minimapOff = "Pulsante minimappa disattivato.",
        optBanner = "Mostra banner",
        optBannerReset = "Reimposta posizione banner",
        bannerPosSaved = "Posizione del banner salvata.",
        bannerPosReset = "Posizione del banner reimpostata al punto standard in alto.",
        bannerDragHint = "Posizione del banner libera: trascina il banner dove vuoi e poi blocca di nuovo la posizione.",
    },
    ptPT = {
        subtitle = "Moldura gótica escura para a janela de saque e um banner de nível.",
        gothicFrame = "Moldura gótica: ",
        on = "LIGADA",
        off = "DESLIGADA",
        position = "Posição: ",
        locked = "BLOQUEADA",
        unlocked = "DESBLOQUEADA",
        windowSize = "Tamanho da janela: ",
        frameStyle = "Estilo da moldura: ",
        thin = "(fina)",
        wide = "(larga)",
        slimFrame = "SLIM - moldura fina",
        fullFrame = "FULL - moldura larga",
        resetPosition = "Repor posição",
        ownButtons = "Botões próprios: ",
        ownButtonsOn = "Fila de botões próprios ligada: os botões do jogo ficam ocultos, os nossos só rolam quando TU clicas.",
        ownButtonsOff = "Fila de botões próprios desligada: são usados os botões do jogo.",
        levelUp = "Banner de nível: ",
        levelUpOn = "Banner de nível ligado.",
        levelUpOff = "Banner de nível desligado.",
        levelTestA = "Teste: Deslizar",
        levelClassTest = "Teste de nível: cores das classes (temporário)",
        levelTestB = "Teste: Folioscópio",
        levelCongrats = "A tua jornada sombria continua.",
        levelCongratsWord = "Parabéns",
        testRollLabel = "Rolagem de teste - clica para abrir, clica de novo para fechar:",
        hint = "Dica: coloca Posição em DESBLOQUEADA, abre a rolagem de teste, arrasta a janela para onde queres,\ne volta a pôr Posição em BLOQUEADA. /nlf options abre este painel diretamente.",
        testSub = "Saque de teste fictício - sem rolagem real",
        itemName = "Ametista da Escuridão",
        need = "Necessidade",
        greed = "Ganância",
        pass = "Passar",
        loaded = "carregado. Definições: Opções > Interface > AddOns > NoirLootUp",
        posSaved = "Posição guardada. Bloqueia-a de novo em Opções > AddOns > NoirLootUp.",
        posTaken = "Posição retirada da janela de teste e guardada.",
        testPassed = "Rolagem de teste: passaste.",
        testRolled = "Rolagem de teste (%s): %d / 100",
        testExpired = "Rolagem de teste expirada (%s).",
        testOpened = "Rolagem de teste aberta (%s). É fictícia: sem grupo, sem saque real.",
        posLockedHint = "A posição está bloqueada. Desbloqueia-a nas opções para mover a janela.",
        posLocked = "Posição bloqueada.",
        posUnlocked = "Posição desbloqueada.",
        posUnlockedDrag = "Posição desbloqueada. Arrasta a janela de saque (ou a de teste) para a moveres.",
        styleSet = "Estilo da moldura: %s. Abre a rolagem de teste para o veres.",
        styleSimple = "Estilo da moldura: %s.",
        posReset = "Posição reposta. Será usada a posição predefinida baixa.",
        frameOn = "Moldura gótica ligada.",
        frameOff = "Moldura gótica desligada.",
        scaleSet = "Escala definida para %s.",
        scaleRange = "Usa uma escala entre 0.6 e 2.0, ex.: /noirloot scale 1.0",
        resetDefaults = "Reposto para os valores predefinidos.",
        commands = "Commands: /noirloot options, /noirloot test, /noirloot frame on|off, /noirloot buttons on|off, /noirloot levelup on|off, /noirloot minimap on|off, /noirloot scale 1.0, /noirloot lock|unlock, /noirloot reset",
        status = "Escala %s, moldura gótica %s, bloqueada %s, janelas de saque encontradas: %s",
        yes = "sim",
        no = "não",
        sectionLoot = "Janela de saque",
        sectionDebug = "Depuração",
        sectionLevel = "Level-Up",
        optGothic = "Moldura gótica",
        optButtons = "Botões próprios",
        optLock = "Bloquear posição",
        optCollect = "Coletar janelas de depuração aqui",
        showMinimap = "Mostrar botão do minimapa",
        minimapOn = "Botão do minimapa ativado.", minimapOff = "Botão do minimapa desativado.",
        optBanner = "Mostrar banner",
        optBannerReset = "Repor posição do banner",
        bannerPosSaved = "Posição do banner guardada.",
        bannerPosReset = "Posição do banner reposta no ponto padrão no topo.",
        bannerDragHint = "Posição do banner livre: arrasta o banner para onde queres e volta a bloquear a posição.",
    },
    ruRU = {
        subtitle = "Тёмная готическая рамка для окна добычи и баннер повышения уровня.",
        gothicFrame = "Готическая рамка: ",
        on = "ВКЛ",
        off = "ВЫКЛ",
        position = "Позиция: ",
        locked = "ЗАКРЕПЛЕНА",
        unlocked = "СВОБОДНА",
        windowSize = "Размер окна: ",
        frameStyle = "Стиль рамки: ",
        thin = "(тонкая)",
        wide = "(широкая)",
        slimFrame = "SLIM - тонкая рамка",
        fullFrame = "FULL - широкая рамка",
        resetPosition = "Сбросить позицию",
        ownButtons = "Свои кнопки: ",
        ownButtonsOn = "Свой ряд кнопок включён: кнопки игры скрыты, наши бросают только когда ВЫ нажимаете.",
        ownButtonsOff = "Свой ряд кнопок выключен: используются кнопки игры.",
        levelUp = "Баннер уровня: ",
        levelUpOn = "Баннер уровня включён.",
        levelUpOff = "Баннер уровня выключен.",
        levelTestA = "Тест: Скольжение",
        levelClassTest = "Тест уровня: цвета классов (временно)",
        levelTestB = "Тест: Анимация",
        levelCongrats = "Ваше тёмное путешествие продолжается.",
        levelCongratsWord = "Поздравляем",
        testRollLabel = "Тестовый бросок - нажмите, чтобы открыть, нажмите ещё раз, чтобы закрыть:",
        hint = "Совет: поставьте Позицию на СВОБОДНА, откройте тестовый бросок, перетащите окно в нужное место,\nзатем верните Позицию на ЗАКРЕПЛЕНА. /nlf options открывает эту панель напрямую.",
        testSub = "Выдуманная тестовая добыча - не настоящий бросок",
        itemName = "Аметист Тьмы",
        need = "Нужно",
        greed = "Не откажусь",
        pass = "Пас",
        loaded = "загружен. Настройки: Настройки > Интерфейс > Модификации > NoirLootUp",
        posSaved = "Позиция сохранена. Закрепите её снова в Настройки > Модификации > NoirLootUp.",
        posTaken = "Позиция взята из тестового окна и сохранена.",
        testPassed = "Тестовый бросок: пас.",
        testRolled = "Тестовый бросок (%s): %d / 100",
        testExpired = "Тестовый бросок истёк (%s).",
        testOpened = "Тестовый бросок открыт (%s). Он выдуманный: нет группы, нет настоящей добычи.",
        posLockedHint = "Позиция закреплена. Освободите её в настройках, чтобы переместить окно.",
        posLocked = "Позиция закреплена.",
        posUnlocked = "Позиция свободна.",
        posUnlockedDrag = "Позиция свободна. Перетащите окно добычи (или тестовое окно), чтобы переместить его.",
        styleSet = "Стиль рамки: %s. Откройте тестовый бросок, чтобы увидеть.",
        styleSimple = "Стиль рамки: %s.",
        posReset = "Позиция сброшена. Будет использована низкая позиция по умолчанию.",
        frameOn = "Готическая рамка включена.",
        frameOff = "Готическая рамка выключена.",
        scaleSet = "Масштаб установлен: %s.",
        scaleRange = "Используйте масштаб от 0.6 до 2.0, напр. /noirloot scale 1.0",
        resetDefaults = "Сброшено к настройкам по умолчанию.",
        commands = "Commands: /noirloot options, /noirloot test, /noirloot frame on|off, /noirloot buttons on|off, /noirloot levelup on|off, /noirloot minimap on|off, /noirloot scale 1.0, /noirloot lock|unlock, /noirloot reset",
        status = "Масштаб %s, готическая рамка %s, закреплена %s, найдено окон добычи: %s",
        yes = "да",
        no = "нет",
        sectionLoot = "Окно добычи",
        sectionDebug = "Отладка",
        sectionLevel = "Level-Up",
        optGothic = "Готическая рамка",
        optButtons = "Свои кнопки",
        optLock = "Закрепить позицию",
        optCollect = "Собирать окна отладки здесь",
        showMinimap = "Показывать кнопку миникарты",
        minimapOn = "Кнопка миникарты включена.", minimapOff = "Кнопка миникарты выключена.",
        optBanner = "Показывать баннер",
        optBannerReset = "Сбросить позицию баннера",
        bannerPosSaved = "Позиция баннера сохранена.",
        bannerPosReset = "Позиция баннера сброшена на стандартную точку наверху.",
        bannerDragHint = "Позиция баннера свободна: перетащите баннер в нужное место и снова закрепите позицию.",
    },
}
-- Regional variants share a translation.
TEXTS.enGB = TEXTS.enUS
TEXTS.esMX = TEXTS.esES
TEXTS.ptBR = TEXTS.ptPT
local L = TEXTS[CLIENT_LOCALE] or TEXTS.enUS

local function GetDB()
    if type(NoirLootUpDB) ~= "table" then
        NoirLootUpDB = {}
    end
    -- 0.25.0 (Martin): the size choice is gone from the menu;
    -- the loot window simply stays at 1.0.
    NoirLootUpDB.scale = 1.0
    if type(NoirLootUpDB.border) ~= "boolean" then
        NoirLootUpDB.border = defaults.border
    end
    if type(NoirLootUpDB.locked) ~= "boolean" then
        NoirLootUpDB.locked = defaults.locked
    end
    if type(NoirLootUpDB.ownButtons) ~= "boolean" then
        NoirLootUpDB.ownButtons = defaults.ownButtons
    end
    if type(NoirLootUpDB.collectDebug) ~= "boolean" then
        NoirLootUpDB.collectDebug = defaults.collectDebug
    end
    if type(NoirLootUpDB.levelUp) ~= "boolean" then
        NoirLootUpDB.levelUp = defaults.levelUp
    end
    if type(NoirLootUpDB.bannerLocked) ~= "boolean" then
        NoirLootUpDB.bannerLocked = defaults.bannerLocked
    end
    if NoirLootUpDB.artStyle ~= "slim" and NoirLootUpDB.artStyle ~= "full" then
        NoirLootUpDB.artStyle = "slim"
    end
    if type(NoirLootUpDB.minimapAngle) ~= "number" then
        NoirLootUpDB.minimapAngle = defaults.minimapAngle
    end
    if type(NoirLootUpDB.showMinimapButton) ~= "boolean" then
        NoirLootUpDB.showMinimapButton = defaults.showMinimapButton
    end
    -- Note: QUALITY_COLORS is defined further down, so validate by range here.
    if type(NoirLootUpDB.testQuality) ~= "number"
        or NoirLootUpDB.testQuality < 0 or NoirLootUpDB.testQuality > 6 then
        NoirLootUpDB.testQuality = 4
    end
    if not NoirLootUpDB.migratedScale100 then
        -- Martin decided on 19.12.: default size 1.0 is best. Users who
        -- still carry the old default 1.15 in their SavedVariables are
        -- moved to 1.0 once; a scale chosen later is never touched.
        if NoirLootUpDB.scale == 1.15 then
            NoirLootUpDB.scale = 1.0
        end
        NoirLootUpDB.migratedScale100 = true
    end
    return NoirLootUpDB
end

-- ---------- Gothic border ----------

local function EnsureBorder(frame)
    if frame.NoirBorder then
        return frame.NoirBorder
    end

    local border
    local ok, created = pcall(CreateFrame, "Frame", nil, frame, "BackdropTemplate")
    if ok and created then
        border = created
    else
        border = CreateFrame("Frame", nil, frame)
    end

    border:SetPoint("TOPLEFT", frame, "TOPLEFT", -7, 7)
    border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 7, -7)

    if border.SetBackdrop then
        border:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 18,
            insets = { left = 5, right = 5, top = 5, bottom = 5 },
        })
        border:SetBackdropColor(0.02, 0.01, 0.05, 0.95)
        border:SetBackdropBorderColor(0.38, 0.06, 0.55, 1)
    end

    if frame.GetFrameLevel and border.SetFrameLevel then
        border:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
    end

    frame.NoirBorder = border
    return border
end

-- ---------- Position (move / lock) ----------

local function GetAnchorFrame()
    return _G.GroupLootFrame1 or _G.GroupLootContainer
end

local function SavePosition(frame)
    local db = GetDB()
    if frame and frame.GetPoint then
        local point, _, relPoint, x, y = frame:GetPoint()
        if point then
            db.pos = { point = point, relPoint = relPoint or point, x = x or 0, y = y or 0 }
        end
    end
end

-- Default position (Martin, 19.12.): a good bit lower than the
-- game's own spot, so the roll window sits below the screen centre.
local DEFAULT_POS = { point = "CENTER", relPoint = "CENTER", x = 0, y = -380 }

local function ApplyPos(frame, pos)
    if frame and pos and frame.ClearAllPoints and frame.SetPoint then
        local p = { point = pos.point, relPoint = pos.relPoint or pos.point,
            x = pos.x or 0, y = pos.y or 0 }
        -- Safety (0.14.2, after Martin's group test): a saved position
        -- must never park a roll window (mostly) off-screen. A bad
        -- db.pos once made the whole loot window "disappear" in a
        -- real group, so clamp centre points to the visible area and
        -- fall back to the default for extreme values.
        local okW, W = pcall(function() return UIParent:GetWidth() end)
        local okH, H = pcall(function() return UIParent:GetHeight() end)
        if okW and okH and W and H and W > 0 and H > 0 then
            if p.point == "CENTER" then
                local maxX = math.max(0, W / 2 - 60)
                local maxY = math.max(0, H / 2 - 30)
                if p.x > maxX then p.x = maxX elseif p.x < -maxX then p.x = -maxX end
                if p.y > maxY then p.y = maxY elseif p.y < -maxY then p.y = -maxY end
            elseif math.abs(p.x) > W or math.abs(p.y) > H then
                p = { point = DEFAULT_POS.point, relPoint = DEFAULT_POS.relPoint,
                    x = DEFAULT_POS.x, y = DEFAULT_POS.y }
            end
        end
        frame:ClearAllPoints()
        frame:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
        -- Hard check (0.14.3): whatever anchor type was saved, the
        -- window's centre must end up on the visible screen. A stale
        -- non-CENTER point (e.g. saved while dragging the test
        -- window) could park the real roll window at the very edge
        -- of the screen in a group run, where it looked like it
        -- "never appeared". If the centre is off-screen, fall back
        -- to the lowered default position.
        if okW and okH and frame.GetCenter then
            local okC, cx, cy = pcall(frame.GetCenter, frame)
            if okC and type(cx) == "number" and type(cy) == "number" then
                if cx < 20 or cx > W - 20 or cy < 20 or cy > H - 20 then
                    frame:ClearAllPoints()
                    frame:SetPoint(DEFAULT_POS.point, UIParent,
                        DEFAULT_POS.relPoint, DEFAULT_POS.x, DEFAULT_POS.y)
                end
            end
        end
    end
end

local function RestorePosition(frame)
    -- A position the user dragged to always wins; otherwise the
    -- lowered default applies (also after "Reset Position").
    ApplyPos(frame, GetDB().pos or DEFAULT_POS)
end

local StyleFrame -- forward declaration; defined with the styling code below

-- 0.30.30: stack dragging (Martin's wish): dragging one
-- window takes the windows stacked after it along, live.
-- The dragged frame itself is moved by StartMoving; the
-- followers anchored to UIParent get the same delta on
-- every tick, followers chained to the previous window
-- follow through the chain on their own.
local NoirDragState = nil
local function NoirDragBegin(self, entries, selfOrder)
    local st = { dragged = self, draggedOrder = selfOrder or 0,
        list = {} }
    local okP, _, _, _, sx, sy = pcall(self.GetPoint, self, 1)
    st.startX = sx or 0
    st.startY = sy or 0
    -- 0.30.31: screen bounds of the whole group, so the
    -- stack can never be dragged off the edge (Martin's
    -- test). Edges of the dragged frame and every follower
    -- are recorded once; the delta is clamped against them.
    st.minLeft, st.maxRight = math.huge, -math.huge
    st.minBottom, st.maxTop = math.huge, -math.huge
    local function RecordEdges(f)
        if not f or not f.GetLeft then return end
        local l = f:GetLeft()
        local r = f:GetRight()
        local bo = f:GetBottom()
        local to = f:GetTop()
        if l and r and bo and to then
            if l < st.minLeft then st.minLeft = l end
            if r > st.maxRight then st.maxRight = r end
            if bo < st.minBottom then st.minBottom = bo end
            if to > st.maxTop then st.maxTop = to end
        end
    end
    RecordEdges(self)
    local okW, uw = pcall(function() return UIParent:GetWidth() end)
    local okH, uh = pcall(function() return UIParent:GetHeight() end)
    st.uiW = (okW and uw) or 0
    st.uiH = (okH and uh) or 0
    for _, e in ipairs(entries) do
        local f = e.f
        if f and f ~= self and f.GetPoint and
            (not f.IsShown or f:IsShown()) then
            local ok, pt, relTo, rp, fx, fy = pcall(f.GetPoint, f, 1)
            if ok and pt and type(fx) == "number" and
                type(fy) == "number" then
                st.list[#st.list + 1] = { f = f,
                    order = e.order or 0, point = pt,
                    relPoint = rp, x = fx, y = fy,
                    ui = (relTo == nil or relTo == UIParent) }
                RecordEdges(f)
            end
        end
    end
    NoirDragState = st
    if self.HookScript and not self.NoirDragHook then
        self.NoirDragHook = true
        self:HookScript("OnUpdate", function(frame)
            local d = NoirDragState
            if not d or d.dragged ~= frame then return end
            local ok2, _, _, _, cx, cy = pcall(frame.GetPoint,
                frame, 1)
            if not ok2 or type(cx) ~= "number" then return end
            local dx, dy = cx - d.startX, cy - d.startY
            -- 0.30.31: clamp the delta so no window of the
            -- group leaves the screen.
            if d.uiW and d.uiW > 0 and d.minLeft ~= math.huge then
                if dx < -d.minLeft then dx = -d.minLeft end
                if dx > d.uiW - d.maxRight then
                    dx = d.uiW - d.maxRight
                end
                if dy < -d.minBottom then dy = -d.minBottom end
                if dy > d.uiH - d.maxTop then
                    dy = d.uiH - d.maxTop
                end
            end
            if dx == 0 and dy == 0 then return end
            for _, e in ipairs(d.list) do
                if e.ui and e.order > d.draggedOrder then
                    e.f:ClearAllPoints()
                    e.f:SetPoint(e.point, UIParent, e.relPoint,
                        e.x + dx, e.y + dy)
                end
            end
        end)
    end
end
local function NoirDragEnd()
    NoirDragState = nil
end

local function MakeMovable(frame)
    if not frame or frame.NoirMovable then
        return
    end
    frame.NoirMovable = true
    if frame.SetMovable then frame:SetMovable(true) end
    -- 0.30.31: the dragged window itself stays on screen.
    if frame.SetClampedToScreen then
        pcall(frame.SetClampedToScreen, frame, true)
    end
    if frame.EnableMouse then frame:EnableMouse(true) end
    if frame.RegisterForDrag then frame:RegisterForDrag("LeftButton") end
    frame:SetScript("OnDragStart", function(self)
        if not GetDB().locked then
            -- 0.30.30: register the stack for live following.
            local entries, myOrder = {}, 1
            for i = 1, 4 do
                local f = _G["GroupLootFrame" .. i]
                if f then
                    entries[#entries + 1] = { f = f, order = i }
                    if f == self then myOrder = i end
                end
            end
            NoirDragBegin(self, entries, myOrder)
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        NoirDragEnd()
        self:StopMovingOrSizing()
        if self == GetAnchorFrame() then
            SavePosition(self)
            Print(L.posSaved)
        else
            -- Settle the stack at the dropped shape: the
            -- spacing code adopts the dropped anchors as the
            -- new bases (see SpaceRollWindows).
            for i = 1, 4 do
                local f = _G["GroupLootFrame" .. i]
                if f and f ~= self and StyleFrame and
                    (not f.IsShown or f:IsShown()) then
                    StyleFrame(f, GetDB())
                end
            end
        end
    end)
    if frame.HookScript then
        frame:HookScript("OnShow", function(self)
            -- Only the anchor frame ever gets our position (0.14.2).
            -- Before, EVERY roll frame was yanked to the anchor point
            -- on show, which tore frames 2-4 out of the game's own
            -- stacking chain - and with a bad saved position the whole
            -- loot window ended up off-screen in Martin's group test.
            if self == GetAnchorFrame() then
                RestorePosition(self)
            end
        end)
    end
end

-- ---------- Loot quality colours (Martin's idea, 19.12.) ----------
-- The fine purple accents of the frame take the colour of the loot:
-- epic = purple, rare = blue, uncommon = green, and so on.

local QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62 }, -- poor, grey
    [1] = { 1.00, 1.00, 1.00 }, -- common, white
    [2] = { 0.12, 1.00, 0.00 }, -- uncommon, green
    [3] = { 0.00, 0.35, 1.00 }, -- rare, strong vivid blue (Martin: stronger)
    [4] = { 0.64, 0.21, 0.93 }, -- epic, purple
    [5] = { 1.00, 0.78, 0.12 }, -- legendary, golden yellow (Martin: more yellow than orange)
    [6] = { 0.90, 0.80, 0.50 }, -- artifact, light gold
}
local QUALITY_NAMES = {
    [0] = "Poor", [1] = "Common", [2] = "Uncommon", [3] = "Rare",
    [4] = "Epic", [5] = "Legendary", [6] = "Artifact",
}

-- Quality names in the client's own language: the client provides
-- ITEM_QUALITY0_DESC .. ITEM_QUALITY6_DESC; fall back to English.
local function QualityName(q)
    local g = _G["ITEM_QUALITY" .. tostring(q) .. "_DESC"]
    if type(g) == "string" and g ~= "" then return g end
    return QUALITY_NAMES[q] or "?"
end

-- Muted factor (0.19.6/0.19.7, Martin): the countdown bar's pure
-- quality colour was too garish - above all its bright green.
-- Only the bars use the muted variant (62% + a touch of grey);
-- the frame accent keeps the full colour.
local QUALITY_MUTE = 0.62
local function MuteColor(r, g, b)
    local l = (r + g + b) / 3
    local mix = 0.12
    r = (r * (1 - mix) + l * mix) * QUALITY_MUTE
    g = (g * (1 - mix) + l * mix) * QUALITY_MUTE
    b = (b * (1 - mix) + l * mix) * QUALITY_MUTE
    return r, g, b
end

local function GetQualityColor(q)
    -- Own table wins: Martin wants a stronger blue and a more yellow
    -- legendary than the game's built-in ITEM_QUALITY_COLORS.
    local c = QUALITY_COLORS[q]
    if c then
        return c[1], c[2], c[3]
    end
    if ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] then
        local cc = ITEM_QUALITY_COLORS[q]
        return cc.r, cc.g, cc.b
    end
    local d = QUALITY_COLORS[4]
    return d[1], d[2], d[3]
end

-- Muted variant ONLY for the countdown bars (0.19.7, Martin's
-- correction: only the bar that runs down gets toned down, the
-- frame accent and everything else keep the full colour).
local function GetTimerBarColor(q)
    local r, g, b = GetQualityColor(q)
    return MuteColor(r, g, b)
end

local pendingQuality = nil -- quality of the most recent START_LOOT_ROLL

local function ResolveFrameQuality(frame)
    local rid = frame.rollID
    if (not rid) and frame.GetID then
        local ok, id = pcall(frame.GetID, frame)
        if ok and id and id > 0 then rid = id end
    end
    if rid and GetLootRollItemInfo then
        local ok, _, _, _, quality = pcall(GetLootRollItemInfo, rid)
        if ok and type(quality) == "number" and QUALITY_COLORS[quality] then
            return quality
        end
    end
    return nil
end

-- 0.30.0: the game itself tints the roll window's own
-- background texture with the item's quality colour. Proof
-- (the colleague's debug, 2026-12-22): texture 609618 at
-- 286x76 sat at rgb 0.12,1.00,0.00 on an Uncommon roll -
-- exactly the standard quality colour, and our code never
-- colours a game texture (the only SetVertexColor calls in
-- this file target our own accent). On Martin's client his
-- UI pack keeps that background white, which is why only
-- the colleague saw the green surface behind our frame.
-- Fix: reset the window's OWN texture regions to white
-- whenever we style it. Children are not touched - the
-- icon frame keeps its own quality border.
local function WhitenWindowBackground(frame)
    if not frame or not frame.GetRegions then return end
    local fw = frame.GetWidth and frame:GetWidth() or 0
    local fh = frame.GetHeight and frame:GetHeight() or 0
    local okR, regs = pcall(function()
        return { frame:GetRegions() } end)
    if not okR or not regs then return end
    for _, r in ipairs(regs) do
        if r and r.GetObjectType
            and r:GetObjectType() == "Texture"
            and r.GetVertexColor then
            local cr, cg, cb = r:GetVertexColor()
            if cr and (math.abs(cr - 1) > 0.01
                or math.abs(cg - 1) > 0.01
                or math.abs(cb - 1) > 0.01) then
                local rw = r.GetWidth and r:GetWidth() or 0
                local rh = r.GetHeight and r:GetHeight() or 0
                if fw > 0 and rw >= fw - 2 and rh >= fh - 2 then
                    -- Full-window background: keep it, just
                    -- neutralise the tint.
                    if r.SetVertexColor then
                        pcall(r.SetVertexColor, r, 1, 1, 1)
                    end
                else
                    -- 0.30.3: the tinted INNER background is a
                    -- frame graphic of the game. Whitening only
                    -- turned it from green to grey - it stayed
                    -- visible as the colleague's "grey frame".
                    -- Hide it outright and remember it for the
                    -- debug dump.
                    if r.Hide then pcall(r.Hide, r) end
                    if r.SetAlpha then pcall(r.SetAlpha, r, 0) end
                    frame.NoirHidBg = frame.NoirHidBg or {}
                    frame.NoirHidBg[r] = true
                end
            end
        end
    end
end

local function SetFrameQuality(frame, q)
    if type(q) ~= "number" or not QUALITY_COLORS[q] then q = 4 end
    frame.NoirQuality = q
    if frame.NoirAccent and frame.NoirAccent.SetVertexColor then
        local r, g, b = GetQualityColor(q)
        frame.NoirAccent:SetVertexColor(r, g, b)
    end
    -- The game may apply its background tint at the same
    -- moment the quality becomes known - whiten again here.
    WhitenWindowBackground(frame)
end

-- ---------- Custom gothic artwork (TGA texture) ----------

-- Measured openings of the two artwork textures (fractions of the
-- texture): "full" is the first ornate design, "slim" is the thin version
-- Martin asked for so stacked loot windows do not overlap as much.
local ART_STYLES = {
    full = { path = "Interface\\AddOns\\NoirLootUp\\Textures\\GothicFrameArt",
             accent = "Interface\\AddOns\\NoirLootUp\\Textures\\GothicFrameArtAccent",
             openW = 0.7832, openH = 0.5488, openCX = 0.4995, openCY = 0.5234 },
    slim = { path = "Interface\\AddOns\\NoirLootUp\\Textures\\GothicFrameSlim",
             accent = "Interface\\AddOns\\NoirLootUp\\Textures\\GothicFrameSlimAccent",
             openW = 0.9316, openH = 0.4541, openCX = 0.4998, openCY = 0.5039 },
}

local function EnsureArtwork(frame)
    local style = ART_STYLES[GetDB().artStyle] or ART_STYLES.slim
    -- 0.30.4 (Martin's idea): our own solid background for the roll
    -- window, the way a full UI pack paints it for him. On a plain
    -- client the window only holds the game's own background
    -- textures - one of them a bright frame graphic the game tints
    -- per quality. A solid dark texture of our own, created after
    -- the game's regions in the BACKGROUND layer, covers them on
    -- every client, so the window looks the same everywhere. The
    -- item name, the buttons and the icon sit in higher layers or
    -- child frames and stay on top.
    -- 0.30.28: the 0.30.25 holder frame was a design error
    -- (Martin's test: buttons, icon and bar all gone). A
    -- child frame at window level +2 paints over everything
    -- that belongs to the window itself - its name text and
    -- icon are regions/children at the window's own level,
    -- the own buttons sit at +1. The background therefore
    -- goes back INTO the window's own texture stack, but
    -- one draw layer higher than before: BORDER instead of
    -- BACKGROUND. That is above the game's background
    -- textures (and hopefully above the grey background of
    -- Martin's UI pack, which must itself sit below the
    -- name and icon, since both stay visible with his pack
    -- on) and below all content: name text (ARTWORK),
    -- icon frame, buttons, timer and art all stay on top.
    -- The gothic texture (0.30.25) stays, with the solid
    -- dark colour as fallback.
    if frame.NoirBgFrame then
        frame.NoirBgFrame:Hide()
        frame.NoirBgFrame = nil
        frame.NoirSolidBg = nil
    end
    if not frame.NoirSolidBg and frame.CreateTexture then
        local bg = frame:CreateTexture(nil, "BORDER")
        if bg then
            bg:SetAllPoints(frame)
            if bg.SetColorTexture then
                bg:SetColorTexture(0.03, 0.03, 0.03, 1)
            end
            if bg.SetTexture then
                pcall(bg.SetTexture, bg,
                    "Interface\\AddOns\\NoirLootUp\\Textures\\GothicWindowBg")
            end
            frame.NoirSolidBg = bg
        end
    end
    -- The art lives in its own transparent overlay frame ABOVE the
    -- roll window (0.14.5). As plain textures of the roll frame it
    -- stayed invisible on Forever's real windows: the game's own
    -- child frames cover the parent's textures, so of everything we
    -- paint, only the border rim (a child frame, sticking out past
    -- the window) ever showed. The holder carries no backdrop and
    -- ignores the mouse, so the roll buttons stay fully clickable.
    local holder = frame.NoirArtFrame
    if not holder then
        local okH, createdH = pcall(CreateFrame, "Frame", nil, frame, "BackdropTemplate")
        if okH and createdH then
            holder = createdH
        else
            holder = CreateFrame("Frame", nil, frame)
        end
        holder:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        holder:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        if holder.EnableMouse then holder:EnableMouse(false) end
        if holder.SetFrameLevel and frame.GetFrameLevel then
            pcall(holder.SetFrameLevel, holder, (frame:GetFrameLevel() or 0) + 5)
        end
        frame.NoirArtFrame = holder
    end
    local tex = frame.NoirArt
    if not tex then
        tex = holder:CreateTexture(nil, "OVERLAY")
        tex:SetAlpha(0.98)
        frame.NoirArt = tex
    end
    local accent = frame.NoirAccent
    if not accent then
        accent = holder:CreateTexture(nil, "OVERLAY")
        accent:SetDrawLayer("OVERLAY", 2)
        frame.NoirAccent = accent
    end
    accent:SetTexture(style.accent)
    tex:SetTexture(style.path)
    -- Exact fit: the texture opening is scaled to the window size in
    -- BOTH dimensions, so the frame bands sit exactly on the window
    -- edges and the window background never sticks out past the frame
    -- (Martin's report on 0.7.0). The slight vertical stretch is
    -- invisible in the ornaments but keeps every corner aligned.
    local w = frame.GetWidth and frame:GetWidth() or 0
    local h = frame.GetHeight and frame:GetHeight() or 0
    if not w or w <= 0 then w = 300 end
    if not h or h <= 0 then h = 100 end
    local tw = w / style.openW
    local th = h / style.openH
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", frame, "CENTER",
        -(style.openCX - 0.5) * tw, (style.openCY - 0.5) * th)
    tex:SetSize(tw, th)
    accent:ClearAllPoints()
    accent:SetPoint("CENTER", frame, "CENTER",
        -(style.openCX - 0.5) * tw, (style.openCY - 0.5) * th)
    accent:SetSize(tw, th)
    if frame.NoirQuality == nil then
        SetFrameQuality(frame, ResolveFrameQuality(frame) or pendingQuality or 4)
    else
        SetFrameQuality(frame, frame.NoirQuality)
    end
    WhitenWindowBackground(frame)
    return tex
end


-- ---------- Roll choice counters (core feature) ----------
-- Small numbers on the Need / Greed / Pass buttons of every roll
-- window: how many group members have already chosen what. Names
-- appear in the tooltip on mouseover (Martin's choice, 19.12.).
-- Data source: the game itself announces every choice as a loot
-- chat system message ("X has selected Need for ..."). We build the
-- match patterns from the client's own LOOT_ROLL_* global strings,
-- so this works in every client language.

local rolls = {}       -- ordered list of roll records
local rollsByID = {}   -- rollID -> record
local rollSeq = 0

-- Diagnostics (0.14.6): the counter badges never appeared on the
-- real windows in Martin's group test, although the frame styling
-- works. Keep the last raw loot/system messages so /nlf debug can
-- show exactly what the game reports when someone rolls - that
-- tells us which link of the chain (message channel, format
-- strings, patterns, records) is broken on Forever.
local debugLootLog = {}
local function LogLootDebug(msg)
    if type(msg) ~= "string" then return end
    table.insert(debugLootLog, msg:sub(1, 220))
    while #debugLootLog > 5 do table.remove(debugLootLog, 1) end
end
local debugParseLog = {}
local debugLastHex = nil
local function LogParseResult(entry)
    table.insert(debugParseLog, entry)
    while #debugParseLog > 5 do table.remove(debugParseLog, 1) end
end

local RemoveRecord -- forward declaration (defined below)
local ClearByItem  -- forward declaration (defined below)
local CleanItemName -- forward declaration (0.19.5: AssignFrameRoll
                    -- above already calls it; as a plain local
                    -- defined further down it resolved to nil and
                    -- crashed on the first roll window opening)
local RefreshAllBadges -- forward declaration (defined below)

local CHOICE_INFO = {
    need  = { label = "Need",  color = { 0.78, 0.55, 1.00 } },
    greed = { label = "Greed", color = { 1.00, 0.85, 0.35 } },
    pass  = { label = "Pass",  color = { 0.80, 0.80, 0.80 } },
}

local function NewRollData()
    return { buckets = { need = {}, greed = {}, pass = {} }, players = {} }
end

local function NewRollRecord(rollID, itemName)
    rollSeq = rollSeq + 1
    local rec = NewRollData()
    rec.rollID = rollID
    rec.itemName = itemName
    rec.seq = rollSeq
    rec.createdAt = (time and time()) or 0
    table.insert(rolls, rec)
    if rollID then rollsByID[rollID] = rec end
    -- Prune old frameless records so the list stays short.
    local now = rec.createdAt
    for i = #rolls, 1, -1 do
        local r = rolls[i]
        if r ~= rec and not r.frame and now > 0 and r.createdAt > 0 and (now - r.createdAt) > 180 then
            if r.rollID then rollsByID[r.rollID] = nil end
            table.remove(rolls, i)
        end
    end
    return rec
end

local function AddChoice(data, player, choice)
    if not data or not player or not CHOICE_INFO[choice] then return end
    local old = data.players[player]
    if old == choice then return end
    if old and data.buckets[old] then
        for i, n in ipairs(data.buckets[old]) do
            if n == player then table.remove(data.buckets[old], i) break end
        end
    end
    data.players[player] = choice
    table.insert(data.buckets[choice], player)
end

-- ----- Badges -----

local function FindRollButton(frame, fields, suffixes)
    for _, field in ipairs(fields) do
        local b = frame[field]
        if b then return b end
    end
    local nm = frame.GetName and frame:GetName()
    if nm then
        for _, suf in ipairs(suffixes) do
            local b = _G[nm .. suf]
            if b then return b end
        end
    end
    return nil
end

-- Own little tooltip frame instead of GameTooltip (Martin): the
-- names list gets a smaller, lighter font (11pt, no outline) while
-- the numbers on the buttons stay big and bold. An own frame also
-- avoids touching the game's shared tooltip fonts.
local namesTooltip = nil

local function EnsureNamesTooltip()
    if namesTooltip then return namesTooltip end
    local t
    local okT, created = pcall(CreateFrame, "Frame", "NoirLootUpNamesTooltip", UIParent, "BackdropTemplate")
    if okT and created then
        t = created
    else
        t = CreateFrame("Frame", "NoirLootUpNamesTooltip", UIParent)
    end
    if t.SetFrameStrata then t:SetFrameStrata("TOOLTIP") end
    if t.SetBackdrop then
        pcall(t.SetBackdrop, t, {
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
        })
        if t.SetBackdropColor then t:SetBackdropColor(0.03, 0.03, 0.05, 0.92) end
        if t.SetBackdropBorderColor then t:SetBackdropBorderColor(0.35, 0.35, 0.40, 1) end
    else
        local bg = t:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(t)
        if bg.SetColorTexture then bg:SetColorTexture(0.03, 0.03, 0.05, 0.92) end
    end
    local fs = t:CreateFontString(nil, "OVERLAY")
    if fs.SetFont then
        -- The chat font, not FRIZQT (0.17.6): FRIZQT has no
        -- Cyrillic glyphs, so Russian player names showed as
        -- boxes in this tooltip. The chat renders those names
        -- fine, so borrow its font file at our 11pt size.
        local chatFont = nil
        if ChatFrame1 and ChatFrame1.GetFont then
            local okF, cf = pcall(ChatFrame1.GetFont, ChatFrame1)
            if okF and type(cf) == "string" then chatFont = cf end
        end
        if not (chatFont and pcall(fs.SetFont, fs, chatFont, 11, "")) then
            pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", 11, "")
        end
    end
    fs:SetPoint("TOPLEFT", t, "TOPLEFT", 7, -6)
    fs:SetJustifyH("LEFT")
    fs:SetTextColor(1, 1, 1)
    t.NoirText = fs
    -- Soft fade (Martin): the tooltip does not pop, it fades in and
    -- out - quick (0.15 s) but smooth. Own tiny driver, no libraries.
    t.NoirFadeTarget = 0
    t:SetAlpha(0)
    t:SetScript("OnUpdate", function(self, elapsed)
        local target = self.NoirFadeTarget or 0
        local a = self:GetAlpha() or 0
        local step = (elapsed or 0) / 0.15
        if a < target then
            a = math.min(target, a + step)
        elseif a > target then
            a = math.max(target, a - step)
        end
        self:SetAlpha(a)
        if target == 0 and a <= 0 then
            self:Hide()
        end
    end)
    t:Hide()
    namesTooltip = t
    return t
end

local function HideNamesTooltip()
    if namesTooltip then
        -- Fade out; the OnUpdate driver hides the frame at alpha 0.
        namesTooltip.NoirFadeTarget = 0
    end
end

-- Class colours for the tooltip names (Martin, 0.17.6): look
-- the player up among the group units and wrap the name in the
-- class colour. Unknown players stay plain white.
local LOCAL_CLASS_TOKENS = {
    Priester = "PRIEST", Hexenmeister = "WARLOCK", ["J\195\164ger"] = "HUNTER",
    Magier = "MAGE", Krieger = "WARRIOR", Paladin = "PALADIN",
    Schamane = "SHAMAN", Druide = "DRUID", Schurke = "ROGUE",
    Todesritter = "DEATHKNIGHT", ["M\195\182nch"] = "MONK",
    ["D\195\164monenj\195\164ger"] = "DEMONHUNTER", Rufer = "EVOKER",
    Priest = "PRIEST", Warlock = "WARLOCK", Hunter = "HUNTER",
    Mage = "MAGE", Warrior = "WARRIOR", Rogue = "ROGUE",
    Shaman = "SHAMAN", Druid = "DRUID", ["Death Knight"] = "DEATHKNIGHT",
    Monk = "MONK", ["Demon Hunter"] = "DEMONHUNTER", Evoker = "EVOKER",
    Sacerdote = "PRIEST", Brujo = "WARLOCK", Cazador = "HUNTER",
    Mago = "MAGE", Guerrero = "WARRIOR", ["Palad\195\173n"] = "PALADIN",
    ["Cham\195\161n"] = "SHAMAN", Druida = "DRUID",
    ["P\195\173caro"] = "ROGUE",
    Guerrier = "WARRIOR", Paladin = "PALADIN", Chasseur = "HUNTER",
    Voleur = "ROGUE", ["Pr\195\170tre"] = "PRIEST", ["Chevalier de la mort"] = "DEATHKNIGHT",
    Chaman = "SHAMAN", Mage = "MAGE", ["D\195\169moniste"] = "WARLOCK",
    Moine = "MONK", Druide = "DRUID", ["Chasseur de d\195\169mons"] = "DEMONHUNTER",
    ["\195\137vocateur"] = "EVOKER", Guerriero = "WARRIOR", Paladino = "PALADIN",
    Cacciatore = "HUNTER", Ladro = "ROGUE", Sacerdote = "PRIEST",
    ["Cavaliere della Morte"] = "DEATHKNIGHT", Sciamano = "SHAMAN", Mago = "MAGE",
    Stregone = "WARLOCK", Monaco = "MONK", Druido = "DRUID",
    ["Cacciatore di Demoni"] = "DEMONHUNTER", Evocatore = "EVOKER", Guerreiro = "WARRIOR",
    Paladino = "PALADIN", ["Ca\195\167ador"] = "HUNTER", Ladino = "ROGUE",
    Sacerdote = "PRIEST", ["Cavaleiro da Morte"] = "DEATHKNIGHT", ["Xam\195\163"] = "SHAMAN",
    Mago = "MAGE", Bruxo = "WARLOCK", Monge = "MONK",
    Druida = "DRUID", ["Ca\195\167ador de Dem\195\179nios"] = "DEMONHUNTER", Evocador = "EVOKER",
    ["\208\146\208\190\208\184\208\189"] = "WARRIOR", ["\208\159\208\176\208\187\208\176\208\180\208\184\208\189"] = "PALADIN", ["\208\158\209\133\208\190\209\130\208\189\208\184\208\186"] = "HUNTER",
    ["\208\160\208\176\208\183\208\177\208\190\208\185\208\189\208\184\208\186"] = "ROGUE", ["\208\150\209\128\208\181\209\134"] = "PRIEST", ["\208\160\209\139\209\134\208\176\209\128\209\140 \209\129\208\188\208\181\209\128\209\130\208\184"] = "DEATHKNIGHT",
    ["\208\168\208\176\208\188\208\176\208\189"] = "SHAMAN", ["\208\156\208\176\208\179"] = "MAGE", ["\208\167\208\181\209\128\208\189\208\190\208\186\208\189\208\184\208\182\208\189\208\184\208\186"] = "WARLOCK",
    ["\208\156\208\190\208\189\208\176\209\133"] = "MONK", ["\208\148\209\128\209\131\208\184\208\180"] = "DRUID", ["\208\158\209\133\208\190\209\130\208\189\208\184\208\186 \208\189\208\176 \208\180\208\181\208\188\208\190\208\189\208\190\208\178"] = "DEMONHUNTER",
    ["\208\159\209\128\208\190\208\177\209\131\208\180\208\184\209\130\208\181\208\187\209\140"] = "EVOKER",
}

local function ClassColoredName(name)
    if type(name) ~= "string" then return name end
    local plain = name:match("^[^%-]+") or name
    local class = nil
    local function classOf(unit)
        if not (UnitExists and UnitExists(unit)) then return nil end
        local n = UnitName and UnitName(unit)
        if not n then return nil end
        -- Forever surnames (0.25.2): UnitName returns only the
        -- first name ("Khardok", "B\195\182ser"), while the loot
        -- chat carries the full name ("Khardok Donnerhuf",
        -- "B\195\182ser Hunter"). Accept the unit when its name
        -- is the full bucket name or its first word - otherwise
        -- the class lookup missed every two-word name and the
        -- tooltip stayed white (Martin's screenshot 2026-12-20).
        if n ~= plain and n ~= name
            and name:sub(1, #n + 1) ~= (n .. " ")
            and plain:sub(1, #n + 1) ~= (n .. " ") then
            return nil
        end
        -- Primary (0.17.8): the GUID lookup returns the class
        -- token reliably on modern clients.
        if UnitGUID and GetPlayerInfoByGUID then
            local guid = UnitGUID(unit)
            if guid then
                local okG, _, classFile = pcall(GetPlayerInfoByGUID, guid)
                if okG and classFile then return classFile end
            end
        end
        if UnitClassBase then
            local okB, c = pcall(UnitClassBase, unit)
            if okB and c then return c end
        end
        if UnitClass then
            -- Forever quirk (debug 2026-12-20): the class TOKEN
            -- (2nd return) is nil for every unit here, so fall
            -- back to the localized class name (1st return) and
            -- translate it ourselves.
            local okU, loc, tok = pcall(UnitClass, unit)
            if okU then
                if tok then return tok end
                if loc and LOCAL_CLASS_TOKENS[loc] then
                    return LOCAL_CLASS_TOKENS[loc]
                end
            end
        end
        return nil
    end
    class = classOf("player")
    if not class then
        for i = 1, 4 do
            class = classOf("party" .. i)
            if class then break end
        end
    end
    if not class then
        for i = 1, 40 do
            class = classOf("raid" .. i)
            if class then break end
        end
    end
    local col = class and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class])
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if col then
        return string.format("|cFF%02X%02X%02X%s|r",
            math.floor((col.r or 1) * 255),
            math.floor((col.g or 1) * 255),
            math.floor((col.b or 1) * 255), name)
    end
    return name
end

local function ShowBadgeTooltip(badge, anchor)
    local frame = badge.NoirFrame
    local data = frame and frame.NoirData
    local key = badge.NoirKey
    local names = (data and data.buckets[key]) or {}
    -- Names only (Martin): no heading, no count - the number on the
    -- button already says how many. Empty choice = no tooltip.
    if #names == 0 then return end
    local t = EnsureNamesTooltip()
    local colored = {}
    for i, n in ipairs(names) do colored[i] = ClassColoredName(n) end
    t.NoirText:SetText(table.concat(colored, "\n"))
    local w = t.NoirText:GetStringWidth() or 0
    local h = t.NoirText:GetStringHeight() or 0
    t:SetSize(w + 14, h + 12)
    t:ClearAllPoints()
    t:SetPoint("BOTTOM", anchor or badge, "TOP", 0, 6)
    if not t:IsShown() then
        t:SetAlpha(0)
    end
    t.NoirFadeTarget = 1
    t:Show()
end

local function MakeBadge(frame, key, btn, fbX)
    local badge = CreateFrame("Frame", nil, frame)
    badge:SetSize(26, 20)
    if badge.SetFrameLevel and frame.GetFrameLevel then
        pcall(badge.SetFrameLevel, badge, (frame:GetFrameLevel() or 0) + 10)
    end
    -- No background plaque (Martin): just the bare number on the
    -- button, with a dark text shadow so it stays readable.
    local fs = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if fs.SetFont then
        -- Bigger and bolder (Martin): game font at 15pt with outline.
        pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", 15, "OUTLINE")
    end
    if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) end
    if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 1) end
    fs:SetAllPoints(badge)
    fs:SetJustifyH("CENTER")
    fs:SetText("0")
    badge.NoirText = fs
    badge.NoirKey = key
    badge.NoirFrame = frame
    -- No mouse on the number itself (Martin): the tooltip belongs
    -- to the roll BUTTON only. The badge stays mouse-transparent,
    -- so hovering the number counts as hovering the button below it.
    if badge.EnableMouse then badge:EnableMouse(false) end
    badge:ClearAllPoints()
    if btn then
        badge:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 5, 5)
    else
        badge:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", fbX, 6)
    end
    badge:Hide()
    return badge
end

local function EnsureBadges(frame)
    if not frame then return nil end
    if frame == _G.GroupLootContainer then return nil end
    -- The counters sit on our own button row while it is active
    -- (Martin), otherwise on the game's buttons. Toggling the row
    -- re-anchors the badges: the old ones are hidden and rebuilt.
    local useOwn = GetDB().ownButtons and frame.NoirOwnButtons
    local mode = useOwn and "own" or "game"
    if frame.NoirBadges then
        if frame.NoirBadgeMode == mode then
            return frame.NoirBadges
        end
        for _, badge in pairs(frame.NoirBadges) do badge:Hide() end
        frame.NoirBadges = nil
    end
    local needBtn, greedBtn, passBtn
    if useOwn then
        needBtn = frame.NoirOwnButtons.need
        greedBtn = frame.NoirOwnButtons.greed
        passBtn = frame.NoirOwnButtons.pass
    else
        needBtn = FindRollButton(frame,
            { "DiceButton", "NeedButton", "RollButton" },
            { "DiceButton", "RollButton", "NeedButton" })
        greedBtn = FindRollButton(frame,
            { "GreedButton" }, { "GreedButton" })
        passBtn = FindRollButton(frame,
            { "PassButton", "DeclineButton" }, { "PassButton", "DeclineButton" })
    end
    frame.NoirBadges = {
        need = MakeBadge(frame, "need", needBtn, -96),
        greed = MakeBadge(frame, "greed", greedBtn, -56),
        pass = MakeBadge(frame, "pass", passBtn, -16),
    }
    frame.NoirBadgeMode = mode
    -- Hovering the roll button itself shows the names as well
    -- (Martin), not only hovering the little number.
    local function HookButton(btn, key)
        if not btn or btn.NoirTooltipHooked or not btn.HookScript then return end
        btn.NoirTooltipHooked = true
        btn:HookScript("OnEnter", function()
            frame.NoirHover = { key = key, anchor = btn }
            local badge = frame.NoirBadges and frame.NoirBadges[key]
            if badge then ShowBadgeTooltip(badge, btn) end
        end)
        btn:HookScript("OnLeave", function()
            if frame.NoirHover and frame.NoirHover.anchor == btn then
                frame.NoirHover = nil
            end
            HideNamesTooltip()
        end)
    end
    HookButton(needBtn, "need")
    HookButton(greedBtn, "greed")
    HookButton(passBtn, "pass")
    return frame.NoirBadges
end

local function RefreshHoverTooltip(frame)
    -- Live tooltip (Martin's report): if the mouse is resting on a
    -- button or number while a choice comes in, the tooltip must
    -- appear / update by itself, without moving the mouse away.
    local hov = frame and frame.NoirHover
    if not hov then return end
    local badge = frame.NoirBadges and frame.NoirBadges[hov.key]
    if not badge then return end
    local data = frame.NoirData
    local names = (data and data.buckets[hov.key]) or {}
    if #names == 0 then
        HideNamesTooltip()
        return
    end
    ShowBadgeTooltip(badge, hov.anchor)
end

-- Duplicate item names (Martin): if the same item is rolled on in
-- two windows at once, the chat messages carry only the item name,
-- so which window a choice belongs to is not 100% certain. The
-- counters of such windows turn RED as a warning; all others stay
-- white. Test windows are clicked directly, so they never count
-- as ambiguous (their data is not in the rolls list anyway).
local function IsAmbiguousRecord(rec)
    if not rec or not rec.itemName then return false end
    local n = 0
    for _, r in ipairs(rolls) do
        if r.itemName == rec.itemName then n = n + 1 end
    end
    return n > 1
end

local function UpdateBadges(frame)
    if not frame then return end
    local badges = frame.NoirBadges
    if not badges then return end
    local data = frame.NoirData
    for key, badge in pairs(badges) do
        if not data then
            badge:Hide()
        else
            local names = data.buckets[key] or {}
            local n = #names
            if n == 0 then
                -- A 0 is never shown (Martin): the number appears
                -- only once someone has actually chosen this.
                badge:Hide()
            else
                badge.NoirText:SetText(n)
                -- All numbers white (Martin), no per-choice colours.
                -- Exception: RED while the same item is rolled in
                -- two windows at once (assignment not certain).
                if IsAmbiguousRecord(data) then
                    badge.NoirText:SetTextColor(1, 0.2, 0.2)
                else
                    badge.NoirText:SetTextColor(1, 1, 1)
                end
                badge:Show()
            end
        end
    end
    RefreshHoverTooltip(frame)
end

RefreshAllBadges = function()
    for i = 1, 4 do
        local fr = _G["GroupLootFrame" .. i]
        if fr and fr.NoirBadges then UpdateBadges(fr) end
    end
end

-- ----- Frame <-> roll assignment -----

local function AssignFrameRoll(frame)
    if not frame or frame.NoirIsTest or frame == _G.GroupLootContainer then return end
    if not (frame.IsShown and frame:IsShown()) then return end
    -- Stale-data guard (0.19.3, Martin): a window must never show a
    -- previous roll's numbers. If the attached record belongs to a
    -- different rollID than the window's current one, drop it.
    if frame.NoirData and frame.rollID
        and frame.NoirData.rollID and frame.NoirData.rollID ~= frame.rollID then
        RemoveRecord(frame.NoirData)
    end
    if frame.NoirData then
        frame.NoirData.frame = frame
        return
    end
    -- Prune old frameless records (a roll lasts 60 s; anything
    -- frameless and older than 90 s is a leftover, not a live roll).
    local nowT = (time and time()) or 0
    if nowT > 0 then
        for i = #rolls, 1, -1 do
            local r = rolls[i]
            if not r.frame and r.createdAt > 0 and (nowT - r.createdAt) > 90 then
                RemoveRecord(r)
            end
        end
    end
    local rec = nil
    local rid = frame.rollID
    if rid and rollsByID[rid] and not rollsByID[rid].frame then
        rec = rollsByID[rid]
    end
    if not rec then
        -- Newest frameless record first, and if the window's item
        -- is known, only a record for that same item may attach.
        local wantItem = nil
        if rid and GetLootRollItemInfo then
            local okI, _, nm = pcall(GetLootRollItemInfo, rid)
            if okI then wantItem = CleanItemName(nm) end
        end
        for i = #rolls, 1, -1 do
            local r = rolls[i]
            if not r.frame
                and (not wantItem or CleanItemName(r.itemName) == wantItem) then
                rec = r
                break
            end
        end
    end
    if rec then
        rec.frame = frame
        frame.NoirData = rec
        frame.NoirRollID = rec.rollID
        -- A new window can make an existing one ambiguous (same
        -- item twice) or the other way round: recolour all.
        RefreshAllBadges()
    end
end

-- ----- Chat message parsing -----

local function EscapePattern(s)
    return (s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

local function FmtPattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local out = "^"
    local pos = 1
    while true do
        local s, e = fmt:find("%s", pos, true)
        if not s then
            -- No $ anchor (0.17.3): Forever's messages carry small
            -- extras (e.g. a trailing full stop) that a strict end
            -- anchor rejected - every single message missed.
            out = out .. EscapePattern(fmt:sub(pos))
            break
        end
        out = out .. EscapePattern(fmt:sub(pos, s - 1)) .. "(.+)"
        pos = e + 1
    end
    return out
end

-- The "[Beute]: " prefix is part of Forever's format strings AND
-- of its messages, yet the anchored patterns never matched - an
-- invisible byte difference around the prefix is the prime
-- suspect (e.g. a non-breaking space). So every format also gets
-- a prefix-free variant, matched against the prefix-free message.
local function StripLootPrefix(m)
    if type(m) ~= "string" then return m end
    -- (0.17.7: the old pattern "^%[.-%]:%s*" was wrong - inside
    -- a character class .- is literal, so it never stripped
    -- "[Beute]: " and the prefix-free variants never existed.)
    local s = m:gsub("^%[[^%]]-%]:%s*", "")
    local nbsp = "\194\160"
    while s:sub(1, 2) == nbsp do s = s:sub(3) end
    return s
end

local choicePatterns = nil
local function GetChoicePatterns()
    if choicePatterns then return choicePatterns end
    choicePatterns = {}
    local function add(fmt, choice, selfOnly)
        local pat = FmtPattern(fmt)
        if pat then
            table.insert(choicePatterns,
                { pat = pat, choice = choice, selfOnly = selfOnly })
        end
        if type(fmt) == "string" then
            local stripped = StripLootPrefix(fmt)
            if stripped ~= fmt then
                local pat2 = FmtPattern(stripped)
                if pat2 then
                    table.insert(choicePatterns,
                        { pat = pat2, choice = choice,
                          selfOnly = selfOnly, stripped = true })
                end
            end
        end
    end
    add(_G.LOOT_ROLL_NEED, "need")
    add(_G.LOOT_ROLL_GREED, "greed")
    add(_G.LOOT_ROLL_PASSED, "pass")
    add(_G.LOOT_ROLL_PASSED_AUTO, "pass")
    add(_G.LOOT_ROLL_DISENCHANT, "greed")
    add(_G.LOOT_ROLL_NEED_SELF, "need", true)
    add(_G.LOOT_ROLL_GREED_SELF, "greed", true)
    add(_G.LOOT_ROLL_PASSED_SELF, "pass", true)
    add(_G.LOOT_ROLL_DISENCHANT_SELF, "greed", true)
    return choicePatterns
end

local function PlainItemName(linkText)
    if type(linkText) ~= "string" then return nil end
    return linkText:match("%[(.-)%]") or linkText
end

-- Normalised item name for record matching (0.19.3): the name from
-- GetLootRollItemInfo and the name inside a chat message's item
-- link can differ in colour codes, link wrappers or stray spaces -
-- when they did, RegisterChoice created a SECOND record for the
-- same roll and the window kept showing the previous roll's stale
-- record (Martin: numbers/names from a roll nobody had made yet).
CleanItemName = function(s)
    if type(s) ~= "string" then return nil end
    local m = s
    m = m:gsub("|cn[^:|]*:", "")
    m = m:gsub("|c%x%x%x%x%x%x%x%x", "")
    m = m:gsub("|r", "")
    m = m:gsub("|H.-|h%[(.-)%]|h", "[%1]")
    m = m:gsub("|H.-|h(.-)|h", "%1")
    m = PlainItemName(m) or m
    m = m:gsub("^%s+", ""):gsub("%s+$", "")
    m = m:gsub("\194\160", " ")
    return m
end

local function TrimPlayerName(s)
    if type(s) ~= "string" then return s end
    s = s:gsub("\194\160", " ")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    return s
end

local function RegisterChoice(player, choice, itemText)
    player = TrimPlayerName(player)
    if not player or player == "" then return end
    local itemName = CleanItemName(itemText)
    local rec = nil
    for _, r in ipairs(rolls) do
        if CleanItemName(r.itemName) == itemName and not r.players[player] then
            rec = r
            break
        end
    end
    if not rec then
        rec = NewRollRecord(nil, itemName)
    end
    AddChoice(rec, player, choice)
    if rec.frame then
        UpdateBadges(rec.frame)
    else
        for i = 1, 4 do
            local fr = _G["GroupLootFrame" .. i]
            if fr and not fr.NoirData and fr.IsShown and fr:IsShown() then
                AssignFrameRoll(fr)
                UpdateBadges(fr)
            end
        end
    end
end

local endPatterns = nil
local function GetEndPatterns()
    if endPatterns then return endPatterns end
    endPatterns = {}
    local function add(fmt, selfOnly)
        local pat = FmtPattern(fmt)
        if pat then
            table.insert(endPatterns, { pat = pat, selfOnly = selfOnly })
        end
        if type(fmt) == "string" then
            local stripped = StripLootPrefix(fmt)
            if stripped ~= fmt then
                local pat2 = FmtPattern(stripped)
                if pat2 then
                    table.insert(endPatterns,
                        { pat = pat2, selfOnly = selfOnly, stripped = true })
                end
            end
        end
    end
    add(_G.LOOT_ROLL_WON)
    add(_G.LOOT_ROLL_WON_SELF, true)
    add(_G.LOOT_ROLL_YOU_WON, true)
    add(_G.LOOT_ROLL_ALL_PASSED)
    add(_G.LOOT_ROLL_ALL_PASSED_SELF, true)
    return endPatterns
end

local LooseParseMessage -- forward declaration (defined below)

-- Forever's raw messages can carry colour codes and full item
-- links; flatten both so the patterns see the same clean text the
-- player sees in the chat window.
local function NormalizeLootMessage(msg)
    if type(msg) ~= "string" then return msg end
    local m = msg
    m = m:gsub("|cn[^:|]*:", "")
    m = m:gsub("|c%x%x%x%x%x%x%x%x", "")
    m = m:gsub("|r", "")
    m = m:gsub("|H.-|h%[(.-)%]|h", "[%1]")
    m = m:gsub("|H.-|h(.-)|h", "%1")
    return m
end

local function HandleLootMessage(msg, channel)
    if type(msg) ~= "string" then return end
    local tag = channel or "?"
    local function attempt(m)
        local sm = StripLootPrefix(m)
        for _, entry in ipairs(GetChoicePatterns()) do
            local target = entry.stripped and sm or m
            if entry.selfOnly then
                local item = target:match(entry.pat)
                if item then
                    LogParseResult("TREFFER[" .. tag .. "] " .. entry.choice ..
                        " (selbst), Item: " .. tostring(PlainItemName(item)))
                    RegisterChoice((UnitName and UnitName("player")) or "You",
                        entry.choice, item)
                    return true
                end
            else
                local who, item = target:match(entry.pat)
                if who and item then
                    LogParseResult("TREFFER[" .. tag .. "] " .. entry.choice ..
                        ", Spieler: " .. tostring(who) ..
                        ", Item: " .. tostring(PlainItemName(item)))
                    RegisterChoice(who, entry.choice, item)
                    return true
                end
            end
        end
        -- No choice message: maybe the roll just ended (winner
        -- announced or everyone passed) - then the counters for
        -- that item clear.
        for _, entry in ipairs(GetEndPatterns()) do
            local etarget = entry.stripped and sm or m
            if entry.selfOnly then
                local item = etarget:match(entry.pat)
                if item then
                    LogParseResult("ENDE-TREFFER[" .. tag .. "] (selbst), Item: " ..
                        tostring(PlainItemName(item)))
                    ClearByItem(item)
                    return true
                end
            else
                local _, item = etarget:match(entry.pat)
                if item then
                    LogParseResult("ENDE-TREFFER[" .. tag .. "], Item: " ..
                        tostring(PlainItemName(item)))
                    ClearByItem(item)
                    return true
                end
            end
        end
        return false
    end
    if attempt(msg) then return end
    local norm = NormalizeLootMessage(msg)
    if norm ~= msg and attempt(norm) then return end
    if LooseParseMessage(norm, tag) then return end
    LogParseResult("KEIN TREFFER[" .. tag .. "]: " .. norm:sub(1, 60))
    local hex = {}
    for i = 1, math.min(48, #norm) do
        hex[#hex + 1] = string.format("%02X", norm:byte(i))
    end
    debugLastHex = table.concat(hex, " ")
end

-- Loose fallback parser (0.17.4): if the format-string patterns
-- still miss, read the message structurally with plain finds that
-- only rely on ASCII anchors ("hat", brackets, the choice word) -
-- immune to prefix, spacing and encoding quirks around them.
local LOOSE_CHOICE_WORDS = {
    Bedarf = "need", Gier = "greed", Need = "need", Greed = "greed",
}
local WS_CLASS = "[ \194\160]"

LooseParseMessage = function(m, tag)
    if type(m) ~= "string" then return false end
    local s = StripLootPrefix(m)
    -- Roll over: '<player> bekommt Beute: [Item]' (or the older
    -- 'erhält Beute' wording) - clear that item's counters.
    local eitem = s:match("bekommt Beute:" .. WS_CLASS .. "*%[(.-)%]")
        or s:match("erh\195\164lt Beute:" .. WS_CLASS .. "*%[(.-)%]")
    if eitem then
        LogParseResult("ENDE[FALLBACK-" .. tag .. "], Item: " .. eitem)
        ClearByItem("[" .. eitem .. "]")
        return true
    end
    -- Own choice: 'Ihr habt "Gier" ausgewählt für: [Item]'
    if s:find("Ihr habt", 1, true) or s:find("You have", 1, true) then
        local w = s:match('"([A-Za-z]+)"')
        local item = s:match("%[(.-)%]")
        if w and item and LOOSE_CHOICE_WORDS[w] then
            LogParseResult("TREFFER[FALLBACK-" .. tag .. "] " ..
                LOOSE_CHOICE_WORDS[w] .. " (selbst), Item: " .. item)
            RegisterChoice((UnitName and UnitName("player")) or "You",
                LOOSE_CHOICE_WORDS[w], "[" .. item .. "]")
            return true
        end
    end
    -- Pass: 'Weitergegeben von <player>: [Item]'
    local pp, pitem = s:match("Weitergegeben von" .. WS_CLASS ..
        "+(.-):" .. WS_CLASS .. "*%[(.-)%]")
    if pp and pitem then
        LogParseResult("TREFFER[FALLBACK-" .. tag .. "] pass" ..
            ", Spieler: " .. pp .. ", Item: " .. pitem)
        RegisterChoice(pp, "pass", "[" .. pitem .. "]")
        return true
    end
    -- Need / Greed / Disenchant: '<player> hat ... [Item] <word> ...'
    local item, word = s:match("%[(.-)%]" .. WS_CLASS .. "*([A-Za-z]+)")
    local player = s:match("^(.-)" .. WS_CLASS .. "*hat" .. WS_CLASS)
    if item and player then
        if word and LOOSE_CHOICE_WORDS[word] then
            LogParseResult("TREFFER[FALLBACK-" .. tag .. "] " ..
                LOOSE_CHOICE_WORDS[word] .. ", Spieler: " .. player ..
                ", Item: " .. item)
            RegisterChoice(player, LOOSE_CHOICE_WORDS[word],
                "[" .. item .. "]")
            return true
        end
        if s:find("Entzauberung", 1, true) then
            LogParseResult("TREFFER[FALLBACK-" .. tag .. "] greed" ..
                " (Entzauberung), Spieler: " .. player ..
                ", Item: " .. item)
            RegisterChoice(player, "greed", "[" .. item .. "]")
            return true
        end
    end
    return false
end

RemoveRecord = function(rec)
    if not rec then return end
    if rec.rollID then rollsByID[rec.rollID] = nil end
    for i, r in ipairs(rolls) do
        if r == rec then table.remove(rolls, i) break end
    end
    if rec.frame then
        if rec.frame.NoirData == rec then
            rec.frame.NoirData = nil
            rec.frame.NoirRollID = nil
        end
        UpdateBadges(rec.frame)
        rec.frame = nil
        -- If this was one of two identical items, the remaining
        -- window is unambiguous again: its numbers go back to white.
        RefreshAllBadges()
    end
end

local function ClearRoll(rollID)
    RemoveRecord(rollID and rollsByID[rollID])
end

ClearByItem = function(itemText)
    local itemName = PlainItemName(itemText)
    if not itemName then return end
    for _, r in ipairs(rolls) do
        if r.itemName == itemName then
            RemoveRecord(r)
            return
        end
    end
end


-- ---------- Own button row on the real roll windows ----------
-- Martin decided on 20.12.: the big own buttons from the test
-- windows (word + game symbol, in a row at the bottom) should
-- also work on the REAL roll windows. Clicking one calls
-- RollOnLoot with the frame's rollID - exactly what the game's
-- own buttons do. Nothing ever happens without his click.
local ROLL_TYPE_BY_CHOICE = { need = 1, greed = 2, pass = 0 }
local ROLL_ICON_BY_CHOICE = {
    need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
    greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
    pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
}

local function FindGameButtons(frame)
    return {
        need = FindRollButton(frame,
            { "DiceButton", "NeedButton", "RollButton" },
            { "DiceButton", "RollButton", "NeedButton" }),
        greed = FindRollButton(frame,
            { "GreedButton" }, { "GreedButton" }),
        pass = FindRollButton(frame,
            { "PassButton", "DeclineButton" }, { "PassButton", "DeclineButton" }),
    }
end

-- The standard search above relies on the buttons being fields of
-- the frame or globals with the classic names. On Forever neither
-- held in Martin's dungeon test (0.17.0): the game's buttons stayed
-- visible and our row landed on top of them. So also scan the
-- frame's children and recognise the roll buttons by the game's own
-- dice / coin / pass textures. Our own buttons and artwork are
-- excluded explicitly.
local ROLL_TEX_FRAG = {
    need = "ui-grouploot-dice",
    greed = "ui-grouploot-coin",
    pass = "ui-grouploot-pass",
}

local function ButtonTextureChoice(child)
    if not child then return nil end
    local paths = {}
    if child.GetNormalTexture then
        local nt = child:GetNormalTexture()
        if nt and nt.GetTexture then paths[#paths + 1] = nt:GetTexture() end
    end
    if child.GetRegions then
        for _, r in pairs({ child:GetRegions() }) do
            if r and r.GetTexture then paths[#paths + 1] = r:GetTexture() end
        end
    end
    for _, p in ipairs(paths) do
        if type(p) == "string" then
            local lp = string.lower(p)
            for choice, frag in pairs(ROLL_TEX_FRAG) do
                if string.find(lp, frag, 1, true) then return choice end
            end
        end
    end
    return nil
end

local function FindGameButtonsDeep(frame)
    local found = FindGameButtons(frame)
    if found.need and found.greed and found.pass then return found end
    if not frame or not frame.GetChildren then return found end
    local ownSet = {}
    if frame.NoirOwnButtons then
        for _, b in pairs(frame.NoirOwnButtons) do ownSet[b] = true end
    end
    if frame.NoirArtFrame then ownSet[frame.NoirArtFrame] = true end
    if frame.NoirBadges then
        for _, b in pairs(frame.NoirBadges) do ownSet[b] = true end
    end
    local function scan(parent, depth)
        if not parent or not parent.GetChildren then return end
        for _, child in pairs({ parent:GetChildren() }) do
            if not ownSet[child] then
                local choice = ButtonTextureChoice(child)
                if choice and not found[choice] then found[choice] = child end
                if depth < 3 then scan(child, depth + 1) end
            end
        end
    end
    scan(frame, 1)
    return found
end

-- Forever re-shows its buttons while the window is up (its own
-- per-frame updates), so a single Hide() on the styling pass is not
-- enough: while our row is active, keep hiding them every tick.
local function RehideGameButtons(frame)
    -- The modern frame keeps ALL its roll buttons inside
    -- LootButtonContainer (Martin's error dump): hide the whole
    -- container and the buttons are gone, no hunting individuals.
    local cont = frame.LootButtonContainer
    if cont and cont.Hide and cont.IsShown and cont:IsShown() then
        cont:Hide()
    end
    local game = frame.NoirGameButtonsCache
    if not (game and game.need and game.greed and game.pass) then
        game = FindGameButtonsDeep(frame)
        if game.need and game.greed and game.pass then
            frame.NoirGameButtonsCache = game
        end
    end
    for _, gb in pairs(game) do
        if gb.Hide and gb.IsShown and gb:IsShown() then gb:Hide() end
    end
end

-- Forward declaration (0.19.2): PinLootTimer is defined further
-- down, but the rehide guard's OnUpdate closure (installed above
-- its definition) calls it every tick. Without this forward
-- declaration Lua resolves the name as a global (nil) inside the
-- closure - "attempt to call a nil value" on every frame tick
-- (Martin's error report 2026-12-20, count 301).
local PinLootTimer
local function InstallRehideGuard(frame)
    if not frame or frame.NoirRehideGuard or not frame.HookScript then return end
    frame.NoirRehideGuard = true
    frame:HookScript("OnUpdate", function(self, elapsed)
        -- Throttled (0.19.4): the guard used to run its deep child
        -- scan on EVERY frame tick, and ForeverCore started
        -- reporting "insecure scripts exceeded execution limit".
        -- Five checks per second are plenty to keep the game's
        -- buttons hidden.
        self.NoirGuardAge = (self.NoirGuardAge or 0) + (elapsed or 0)
        if self.NoirGuardAge < 0.2 then return end
        self.NoirGuardAge = 0
        if self.IsShown and self:IsShown() and GetDB().ownButtons then
            RehideGameButtons(self)
            PinLootTimer(self)
        end
    end)
end

local function SyncOwnButtons(frame)
    local own = frame.NoirOwnButtons
    if not own then return end
    if frame.NoirRowRollID ~= frame.rollID then
        frame.NoirRowRollID = frame.rollID
        frame.NoirRolled = nil
    end
    local game = FindGameButtonsDeep(frame)
    for key, btn in pairs(own) do
        if btn.SetEnabled then
            local enabled = not frame.NoirRolled
            if enabled and key ~= "pass" then
                -- Modern frames carry canNeed / canGreed fields
                -- (seen in Martin's error dump, 0.17.5).
                local can = frame["can" .. key:sub(1, 1):upper() .. key:sub(2)]
                if can == false then enabled = false end
            end
            local gb = game[key]
            if enabled and gb and gb.IsEnabled and not gb:IsEnabled() then
                enabled = false
            end
            btn:SetEnabled(enabled)
        end
    end
end

-- Edge-anchored layout (0.17.8): the row hugs the frame's
-- edges (left button left, right button right, middle centred)
-- instead of fixed offsets computed once from a guessed width -
-- on the real (narrower) modern frame the Pass button slid out
-- on the right. Re-run on every styling pass.
local function LayoutOwnButtons(frame)
    local own = frame.NoirOwnButtons
    if not own then return end
    if own.need then
        own.need:ClearAllPoints()
        own.need:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 6, 6)
    end
    if own.greed then
        own.greed:ClearAllPoints()
        own.greed:SetPoint("BOTTOM", frame, "BOTTOM", 0, 6)
    end
    if own.pass then
        own.pass:ClearAllPoints()
        own.pass:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)
    end
end

-- Pin the game's countdown bar (0.17.9): once the button
-- container is hidden, Forever's layout leaves the Timer bar
-- wherever it lands - on Martin's screenshot it only started
-- at the end of the Greed button, and grey. Pin it like the
-- test window's bar: full width just above our button row,
-- in the item's quality colour.
PinLootTimer = function(frame)
    local timer = frame and frame.Timer
    if not timer or not timer.ClearAllPoints then return end
    timer:ClearAllPoints()
    timer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 34)
    timer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 34)
    -- 0.30.22: y 34 instead of 36 - together with the icon
    -- sitting 3 higher this opens the small gap between the
    -- icon border and the bar that Martin asked for.
    if timer.SetHeight then timer:SetHeight(10) end
    -- 0.30.12: the timer sonde (Tim1, 2026-12-23) found the bar
    -- alive and counting (val 42918/60000, texture shown, alpha
    -- 1) but at frame level 0 - UNDER the roll window itself
    -- (level 1), so the window's own background textures, ours
    -- included, paint over it. Lift it above the window, still
    -- below the art holder (window level + 5).
    if timer.SetFrameLevel and frame.GetFrameLevel then
        pcall(timer.SetFrameLevel, timer,
            frame:GetFrameLevel() + 3)
    end
    local q = frame.NoirQuality
    if q and timer.SetStatusBarColor then
        local r, g, b = GetTimerBarColor(q)
        timer:SetStatusBarColor(r, g, b, 1)
    end
end

-- 0.30.12: with our own buttons off, the game's button
-- container keeps the position Forever's layout gave it -
-- measured live 2026-12-23: it sits outside/under our
-- enlarged window (Need and Greed half behind the frame's
-- right edge, Pass fully outside). Pin it inside the window
-- like the timer, above the window's own background.
local function PinGameContainer(frame)
    local cont = frame and frame.LootButtonContainer
    if not cont or not cont.ClearAllPoints then return end
    -- 0.30.13: keep the container's own size. The 0.30.12 pin
    -- anchored only its two bottom corners, its height
    -- collapsed to 0 (debug Kids showed a 0x0 frame) and the
    -- buttons went invisible inside it.
    local cw = cont.GetWidth and cont:GetWidth() or 0
    local ch = cont.GetHeight and cont:GetHeight() or 0
    cont:ClearAllPoints()
    cont:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 8)
    if cont.SetSize then
        cont:SetSize(cw > 10 and cw or 253, ch > 5 and ch or 30)
    end
    if cont.SetFrameLevel and frame.GetFrameLevel then
        pcall(cont.SetFrameLevel, cont,
            frame:GetFrameLevel() + 3)
    end
    if cont.Show then pcall(cont.Show, cont) end
    -- 0.30.17: line the container's buttons up in a row
    -- ourselves. In 0.30.15 Need and Pass sat inside, but
    -- the Greed coin peeked out BELOW the window's bottom
    -- edge - its game anchor does not follow the container
    -- like its siblings. Creation order inside the
    -- container is the game's own (Need, Greed, Pass); the
    -- icons travel with their buttons, only the row
    -- positions are set here. (0.30.16 was a mislabeled
    -- re-release of the 0.30.15 code, never contained a
    -- fix, and is superseded by this version.)
    if cont.GetChildren then
        local base = frame.GetFrameLevel and frame:GetFrameLevel() or 1
        -- 0.30.19: only buttons the game itself shows get a
        -- slot (the 0.30.17 row code woke the hidden Retail
        -- Transmog button with Show()).
        -- 0.30.20: original order (Martin's call). Before
        -- anything is moved, the shown buttons are sorted by
        -- the left edge the game gave them - that IS the
        -- game's own left-to-right order (Need, Greed, Pass).
        -- After the first pass the row is already sorted, so
        -- later passes keep it stable.
        local shown = {}
        for _, child in pairs({ cont:GetChildren() }) do
            if child and child.IsObjectType and
                child:IsObjectType("Button") and
                child.IsShown and child:IsShown() and
                not (frame.NoirOwnButtons and
                    frame.NoirOwnButtons[child]) then
                local lx = 0
                if child.GetLeft then
                    local okL, v = pcall(child.GetLeft, child)
                    if okL and type(v) == "number" then lx = v end
                end
                shown[#shown + 1] = { b = child, x = lx }
            end
        end
        table.sort(shown, function(a, b2) return a.x < b2.x end)
        for slot, entry in ipairs(shown) do
            local child = entry.b
            child:ClearAllPoints()
            child:SetPoint("BOTTOMLEFT", cont,
                "BOTTOMLEFT", (slot - 1) * 46, 1)
            if child.SetFrameLevel then
                pcall(child.SetFrameLevel, child, base + 4)
            end
        end
    end
end

-- 0.30.32: matte finish (Martin: the bevel looked good
-- but glossy). The gloss was the contrast - bright top
-- band and a near-white top edge. Both are toned down,
-- the bottom band lifted a little: depth stays, shine
-- goes.
-- 0.30.29: 3D bevel for the grey roll buttons (Martin:
-- flat grey is right for the menu, but dull in the roll
-- window - the red client buttons had depth). Built from
-- plain colour bands, no texture file, so no game restart:
-- light top band, dark bottom band, bright top edge, dark
-- bottom edge. Hover brightens, pressed flips the shading,
-- disabled flattens. If the button carries a
-- NoirOnStateChange function it is told the state name
-- ("hover" / "pressed" / "normal" / "disabled").
local function StyleRollButton3D(b)
    local base = b:CreateTexture(nil, "BACKGROUND")
    base:SetAllPoints(b)
    if base.SetColorTexture then
        base:SetColorTexture(0.16, 0.15, 0.14, 1)
    end
    local top = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    top:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -1)
    top:SetHeight(9)
    if top.SetColorTexture then
        top:SetColorTexture(0.235, 0.225, 0.21, 1)
    end
    local bot = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    bot:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
    bot:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    bot:SetHeight(7)
    if bot.SetColorTexture then
        bot:SetColorTexture(0.09, 0.085, 0.08, 1)
    end
    local lineT = b:CreateTexture(nil, "BACKGROUND", nil, 2)
    lineT:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    lineT:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    lineT:SetHeight(1)
    if lineT.SetColorTexture then
        lineT:SetColorTexture(0.36, 0.34, 0.32, 1)
    end
    local lineB = b:CreateTexture(nil, "BACKGROUND", nil, 2)
    lineB:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    lineB:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    lineB:SetHeight(1)
    if lineB.SetColorTexture then
        lineB:SetColorTexture(0.02, 0.02, 0.02, 1)
    end
    if b.SetBackdrop then
        pcall(b.SetBackdrop, b, {
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        if b.SetBackdropBorderColor then
            b:SetBackdropBorderColor(0.45, 0.43, 0.40, 1)
        end
    end
    local hovering, pressed = false, false
    local function paint()
        local state
        if not b:IsEnabled() then
            state = "disabled"
            if base.SetColorTexture then
                base:SetColorTexture(0.11, 0.105, 0.10, 1)
                top:SetColorTexture(0.14, 0.13, 0.125, 1)
                bot:SetColorTexture(0.08, 0.075, 0.07, 1)
            end
        elseif pressed then
            state = "pressed"
            if base.SetColorTexture then
                base:SetColorTexture(0.13, 0.12, 0.115, 1)
                top:SetColorTexture(0.10, 0.095, 0.09, 1)
                bot:SetColorTexture(0.20, 0.19, 0.18, 1)
            end
        elseif hovering then
            state = "hover"
            if base.SetColorTexture then
                base:SetColorTexture(0.20, 0.19, 0.18, 1)
                top:SetColorTexture(0.29, 0.275, 0.26, 1)
                bot:SetColorTexture(0.11, 0.105, 0.10, 1)
            end
        else
            state = "normal"
            if base.SetColorTexture then
                base:SetColorTexture(0.16, 0.15, 0.14, 1)
                top:SetColorTexture(0.235, 0.225, 0.21, 1)
                bot:SetColorTexture(0.09, 0.085, 0.08, 1)
            end
        end
        if b.NoirOnStateChange then b.NoirOnStateChange(state) end
    end
    b:SetScript("OnEnter", function() hovering = true; paint() end)
    b:SetScript("OnLeave", function()
        hovering = false
        pressed = false
        paint()
    end)
    b:SetScript("OnMouseDown", function() pressed = true; paint() end)
    b:SetScript("OnMouseUp", function() pressed = false; paint() end)
    b:SetScript("OnDisable", function() paint() end)
    b:SetScript("OnEnable", function() paint() end)
    return b
end

local function EnsureOwnButtons(frame)
    if frame.NoirOwnButtons then return frame.NoirOwnButtons end
    local own = {}
    local function MakeOwnButton(text, choice)
        -- 0.30.26 (Martin's wish): grey like the options menu
        -- instead of red. The red came from the client's
        -- UIPanelButtonTemplate; the menu buttons have been
        -- hand-built grey since 0.25.0 for the same reason.
        -- Same recipe here: plain button, dark grey fill
        -- (0.16/0.15/0.14), light 1px edge, lighter on hover,
        -- dimmed with grey text while disabled.
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(86, 22)
        b:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 6, 6)
        -- 0.30.29: bevelled 3D grey (see StyleRollButton3D)
        -- instead of the flat 0.30.26 fill.
        StyleRollButton3D(b)
        local iconPath = ROLL_ICON_BY_CHOICE[choice]
        local fs = b:CreateFontString(nil, "OVERLAY",
            "GameFontNormal")
        fs:SetPoint("LEFT", b, "LEFT", 7, 0)
        fs:SetPoint("RIGHT", b, "RIGHT", iconPath and -32 or -7, 0)
        if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
        fs:SetText(text)
        b.NoirText = fs
        b.SetText = function(self, t)
            if self.NoirText then self.NoirText:SetText(t) end
        end
        b.NoirOnStateChange = function(state)
            if state == "disabled" then
                fs:SetTextColor(0.45, 0.45, 0.45, 1)
            else
                fs:SetTextColor(1, 0.82, 0, 1)
            end
        end
        if iconPath then
            local icon = b:CreateTexture(nil, "OVERLAY")
            icon:SetSize(28, 28)
            icon:SetPoint("RIGHT", b, "RIGHT", -3, 0)
            icon:SetTexture(iconPath)
        end
        b:SetScript("OnClick", function()
            local rid = frame.rollID
            if rid and RollOnLoot then
                RollOnLoot(rid, ROLL_TYPE_BY_CHOICE[choice])
                frame.NoirRolled = true
                SyncOwnButtons(frame)
            end
        end)
        return b
    end
    own.need = MakeOwnButton(L.need, "need")
    own.greed = MakeOwnButton(L.greed, "greed")
    own.pass = MakeOwnButton(L.pass, "pass")
    frame.NoirOwnButtons = own
    LayoutOwnButtons(frame)
    return own
end

local function ApplyOwnButtons(frame)
    if not frame or frame.NoirIsTest or frame == _G.GroupLootContainer then return end
    local db = GetDB()
    if db.ownButtons then
        local own = EnsureOwnButtons(frame)
        LayoutOwnButtons(frame)
        for _, btn in pairs(own) do btn:Show() end
        -- Forever rebuilds its roll windows on every show, so the
        -- game's buttons are hidden again on every styling pass.
        local game = FindGameButtonsDeep(frame)
        for _, gb in pairs(game) do
            if gb.Hide then gb:Hide() end
        end
        frame.NoirHidGameButtons = true
        local cont = frame.LootButtonContainer
        if cont and cont.Hide then
            cont:Hide()
            frame.NoirHidContainer = true
        end
        InstallRehideGuard(frame)
        SyncOwnButtons(frame)
    else
        if frame.NoirOwnButtons then
            for _, btn in pairs(frame.NoirOwnButtons) do btn:Hide() end
        end
        if frame.NoirHidGameButtons then
            local game = FindGameButtonsDeep(frame)
            for _, gb in pairs(game) do
                if gb.Show then gb:Show() end
            end
            frame.NoirHidGameButtons = nil
        end
        if frame.NoirHidContainer then
            local cont2 = frame.LootButtonContainer
            if cont2 and cont2.Show then cont2:Show() end
            frame.NoirHidContainer = nil
        end
    end
end

-- ---------- Styling the real roll windows ----------

-- Bigger window + clean inner layout (0.19.3, Martin's wish):
-- the modern roll window is too cramped - the timer bar lay over
-- the item name and the item icon hung over our Need button. So
-- the real windows get extra room (about +30 high, +40 wide over
-- the game's own size) and a fixed layout of our own: icon top
-- left, item name next to it, timer bar below the name, our
-- button row at the bottom. The game resets its window on every
-- show; the styling passes re-apply all of this each time.
local function LayoutRollWindow(frame)
    if not frame or frame.NoirIsTest or frame == _G.GroupLootContainer then return end
    if frame.SetHeight and frame.GetHeight then
        if not frame.NoirOrigH then
            frame.NoirOrigH = frame:GetHeight()
            frame.NoirOrigW = frame:GetWidth()
        end
        local wantH = (frame.NoirOrigH or 68) + 30
        local wantW = (frame.NoirOrigW or 328) + 40
        if math.abs((frame:GetHeight() or 0) - wantH) > 1 then
            frame:SetHeight(wantH)
        end
        if frame.SetWidth and math.abs((frame:GetWidth() or 0) - wantW) > 1 then
            frame:SetWidth(wantW)
        end
    end
    local icon = frame.IconFrame
    if icon and icon.ClearAllPoints and icon.SetPoint then
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -7)
        -- 0.30.22: icon 3 higher than the game's -10 (and the
        -- timer 2 lower, see PinLootTimer) - Martin: between
        -- the icon's green border and the timer bar there
        -- should be a tiny bit of air; at -10/36 the bar
        -- touched the border.
        if icon.SetSize then icon:SetSize(42, 42) end
    end
    -- 0.30.21: centre the icon picture and its quality border
    -- on each other (Martin's report: the green ring belongs
    -- AROUND the item, but hangs distorted off it). Inside
    -- IconFrame the game anchors the picture 34x34 at TOPLEFT
    -- while the border plate sits 42x42 at CENTER with a -2
    -- y offset - the two share no centre, so the ring sits
    -- down-right of the picture. Centre every mid-size
    -- texture region of the icon frame, sizes unchanged.
    if icon and icon.GetRegions then
        local okI, regs = pcall(function()
            return { icon:GetRegions() } end)
        if okI and regs then
            for _, r in ipairs(regs) do
                if r and r.GetObjectType
                    and r:GetObjectType() == "Texture"
                    and r.ClearAllPoints and r.SetPoint then
                    local rw = r.GetWidth and r:GetWidth() or 0
                    if rw >= 30 and rw <= 48 then
                        r:ClearAllPoints()
                        r:SetPoint("CENTER", icon, "CENTER", 0, 0)
                    end
                end
            end
        end
    end
    local name = frame.Name
    if name and name.ClearAllPoints and name.SetPoint then
        name:ClearAllPoints()
        name:SetPoint("TOPLEFT", frame, "TOPLEFT", 62, -14)
        name:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -14)
        if name.SetJustifyH then name:SetJustifyH("LEFT") end
    end
    -- 0.30.2: the 0.27.1 spacing shift is REMOVED - it was
    -- the overlap bug itself. Proof (both clients' debug,
    -- 2026-12-22): window 2's base y from the game's own
    -- GroupLootContainer layout is 150 against window 1 at
    -- y=50 - a distance of 100 for a 97-high window, already
    -- correct, because the container stacks by the frames'
    -- ACTUAL (enlarged) height. Our shift dragged it down
    -- 44 to y=106, a distance of only 56, so the windows
    -- overlapped by 41 and the rear one peeked out behind
    -- the front one as a "smaller frame". The game lays the
    -- real windows out correctly on its own; hands off.
end

-- 0.30.23: stack spacing for the thick ("full") frame art
-- (Martin's report): the full artwork reaches ~36 units
-- below its window, so with the game's own 100-unit stack
-- distance the lower ornament band of one window paints
-- into the window below. Windows 2-4 get extra room per
-- step. This is NOT the 0.27.1 shift (removed in 0.30.2):
-- that one dragged windows because it assumed the game
-- stacked wrongly; here the game's distance is right for
-- the window itself and only the artwork overhang needs
-- the extra air. The slim style keeps the game distance.
local FULL_STACK_EXTRA = 52
-- 0.30.24: 36 was not enough - Martin's test-window shot
-- showed the lower window's top-centre medallion still
-- reaching up over the upper window's Greed button. The
-- full art's top overhang is ~44, so the gap must clear
-- that plus a margin: 52 extra over the game's 100.
-- 0.30.30: the spacing is now Martin's own slider in the
-- options (db.stackGap, 0-100). Until he touches it, the
-- automatic values stay: 52 for the thick frame, 0 for
-- slim (the game's own distance). Once set, his value
-- applies to every style.
local function EffectiveStackGap(db)
    if db.stackGap ~= nil then return db.stackGap end
    if db.border and db.artStyle == "full" then
        return FULL_STACK_EXTRA
    end
    return 0
end
local function SpaceRollWindows(frame, db)
    if not frame or frame.NoirIsTest then return end
    if not frame.GetName or not frame.GetPoint then return end
    -- 0.30.34: never space a hidden window. A hidden frame
    -- still carries its old (already spaced) anchor; adopting
    -- that as the new base sank the stack a step deeper on
    -- every new roll (Martin's report, 2026-12-26).
    if frame.IsShown then
        local okShown, shown = pcall(frame.IsShown, frame)
        if not okShown or not shown then return end
    end
    local idx = tonumber(string.match(frame:GetName() or "",
        "^GroupLootFrame(%d)$"))
    if not idx or idx < 2 then return end
    local extra = (idx - 1) * EffectiveStackGap(db)
    local okP, point, relTo, relPoint, x, y =
        pcall(frame.GetPoint, frame, 1)
    if not okP or not point or type(y) ~= "number" then return end
    if frame.NoirSpacedY == nil or
        math.abs(y - frame.NoirSpacedY) > 0.5 then
        -- First sight, or the game re-anchored the window
        -- itself (re-stack after a window closed): adopt the
        -- game's current anchor as the base.
        frame.NoirBaseY = y
    end
    local target = (frame.NoirBaseY or y) - extra
    if math.abs(y - target) > 0.5 then
        frame:ClearAllPoints()
        local okS = pcall(frame.SetPoint, frame, point,
            relTo or UIParent, relPoint, x, target)
        if okS then frame.NoirSpacedY = target end
    else
        frame.NoirSpacedY = y
    end
end

StyleFrame = function(frame, db)
    if frame.SetScale then
        frame:SetScale(db.scale)
    end
    -- Enlarge FIRST (0.19.3) so the artwork sizing below already
    -- measures the bigger window, not the game's cramped default.
    LayoutRollWindow(frame)
    local border = EnsureBorder(frame)
    local art = EnsureArtwork(frame)
    local q = ResolveFrameQuality(frame)
    if q then
        SetFrameQuality(frame, q)
    elseif pendingQuality then
        SetFrameQuality(frame, pendingQuality)
        pendingQuality = nil
    end
    if db.border then
        border:Show()
        if frame.NoirArtFrame then frame.NoirArtFrame:Show() end
        if art then art:Show() end
        if frame.NoirAccent then frame.NoirAccent:Show() end
    else
        border:Hide()
        if frame.NoirArtFrame then frame.NoirArtFrame:Hide() end
        if art then art:Hide() end
        if frame.NoirAccent then frame.NoirAccent:Hide() end
    end
    -- Core feature: choice counters on the real roll windows.
    if not frame.NoirIsTest and frame ~= _G.GroupLootContainer then
        ApplyOwnButtons(frame)
        EnsureBadges(frame)
        AssignFrameRoll(frame)
        LayoutRollWindow(frame)
        PinLootTimer(frame)
        if not db.ownButtons then PinGameContainer(frame) end
        SpaceRollWindows(frame, db)
        if frame.HookScript and not frame.NoirCountHooks then
            frame.NoirCountHooks = true
            frame:HookScript("OnShow", function(self)
                -- Paint AFTER the game (0.14.4): HookScript runs once
                -- the game's own OnShow is done, and Forever sets its
                -- roll windows up fresh every time they appear - which
                -- quietly undid our styling (only the border rim stayed
                -- visible). So the full style is re-applied here, on
                -- every show, and once more shortly after, to catch
                -- any late game updates.
                StyleFrame(self, GetDB())
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.15, function()
                        if self.IsShown and self:IsShown() then
                            StyleFrame(self, GetDB())
                            AssignFrameRoll(self)
                            UpdateBadges(self)
                        end
                    end)
                end
            end)
            frame:HookScript("OnHide", function(self)
                local rec = self.NoirData
                -- 0.19.3: remove the record entirely when the
                -- window closes. Detaching alone left the old
                -- numbers in the list, and the next window could
                -- pick that stale record up again.
                if rec then RemoveRecord(rec) end
                -- 0.30.34: drop the spacing memory too, so the
                -- next roll starts from the game's fresh anchor
                -- instead of adopting the old spaced position.
                self.NoirBaseY = nil
                self.NoirSpacedY = nil
                self.NoirData = nil
                self.NoirRollID = nil
                self.NoirRolled = nil
                self.NoirRowRollID = nil
                UpdateBadges(self)
            end)
        end
        UpdateBadges(frame)
    end
end

local function ApplyStyle()
    local db = GetDB()
    local found = 0

    for i = 1, 4 do
        local frame = _G["GroupLootFrame" .. i]
        if frame then
            StyleFrame(frame, db)
            MakeMovable(frame)
            found = found + 1
        end
    end

    if found == 0 and _G.GroupLootContainer then
        StyleFrame(_G.GroupLootContainer, db)
        MakeMovable(_G.GroupLootContainer)
        found = 1
    end

    local anchor = GetAnchorFrame()
    if anchor and not (anchor.IsShown and anchor:IsShown()) then
        -- Never yank a roll window that is already on screen
        -- (0.14.3): START_LOOT_ROLL fires ApplyStyle for every
        -- roll, and re-anchoring a visible window mid-loot is
        -- exactly the kind of interference that can make it
        -- vanish. Hidden windows still get the position here,
        -- and the OnShow hook applies it when they appear.
        RestorePosition(anchor)
    end

    return found
end

-- ---------- Fictional test rolls (one window per quality) ----------
-- Martin (19.12.): the remaining test buttons (Uncommon, Rare, Epic,
-- Legendary) toggle their own window - press to open, press again to
-- close, timer closes it too. Different buttons open several windows
-- at once, stacked like real loot rolls, to check the stacking.

local testFrames = {}  -- quality -> frame
local testOrder = {}   -- qualities of the open windows, in open order
-- 0.27.0: the step must clear the whole visible window - the
-- frame is 112 high and the gothic border sticks out 7 above
-- and below (126 total). At 118 the borders interlocked, badly
-- visible at UI scale 1.0. 134 leaves a small clear gap.
local TEST_SLOT_STEP = 134

-- 0.30.30: one step rule for the test stack: the style's
-- base step plus whatever Martin's spacing slider adds
-- over the automatic value.
local function TestSlotStep(db)
    local full = db.border and db.artStyle == "full"
    local base = full and 160 or TEST_SLOT_STEP
    local auto = full and FULL_STACK_EXTRA or 0
    return base + (EffectiveStackGap(db) - auto)
end

local function LayoutTestFrames()
    local basePos = GetDB().pos or DEFAULT_POS
    local step = TestSlotStep(GetDB())
    for i, q in ipairs(testOrder) do
        local f = testFrames[q]
        if f and f.ClearAllPoints then
            f:ClearAllPoints()
            f:SetPoint(basePos.point, UIParent, basePos.relPoint,
                basePos.x, basePos.y + (i - 1) * step)
            -- Each further window also DRAWS above the previous one
            -- (Martin): rising frame level in open order.
            if f.SetFrameLevel then f:SetFrameLevel(10 + i * 2) end
        end
    end
end

local function HideTestFrame(q)
    local f = testFrames[q]
    if not f then return end
    f:Hide()
    for i, qq in ipairs(testOrder) do
        if qq == q then table.remove(testOrder, i) break end
    end
    HideNamesTooltip()
    LayoutTestFrames()
end

local function CreateTestFrame(q)
    -- Modern clients only give SetBackdrop to frames created with
    -- BackdropTemplate. Use the template, fall back to a plain frame,
    -- and only call it if it exists.
    local f
    local okF, createdF = pcall(CreateFrame, "Frame", "NoirLootUpTestFrame" .. q, UIParent, "BackdropTemplate")
    if okF and createdF then
        f = createdF
    else
        f = CreateFrame("Frame", "NoirLootUpTestFrame" .. q, UIParent)
    end
    f.NoirQuality = q
    f.NoirIsTest = true
    f.NoirTimeLeft = 30
    f:SetSize(340, 112)
    f:SetPoint(DEFAULT_POS.point, UIParent, DEFAULT_POS.relPoint, DEFAULT_POS.x, DEFAULT_POS.y)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        if f.SetBackdropColor then f:SetBackdropColor(0.05, 0.04, 0.08, 0.98) end
        if f.SetBackdropBorderColor then f:SetBackdropBorderColor(0.25, 0.25, 0.3, 1) end
    end
    f:SetMovable(true)
    if f.SetClampedToScreen then
        pcall(f.SetClampedToScreen, f, true)
    end
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not GetDB().locked then
            -- 0.30.30: the other test windows follow live.
            local entries, myOrder = {}, 1
            for i, qq in ipairs(testOrder) do
                local tf = testFrames[qq]
                if tf then
                    entries[#entries + 1] = { f = tf, order = i }
                    if tf == self then myOrder = i end
                end
            end
            NoirDragBegin(self, entries, myOrder)
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        NoirDragEnd()
        self:StopMovingOrSizing()
        -- Use the dragged window as a position dummy for the real
        -- anchor: its slot offset is subtracted, so the saved base
        -- position stays the lowest window's spot.
        local anchor = GetAnchorFrame()
        local point, _, relPoint, x, y = self:GetPoint()
        if point then
            local slot = 0
            for i, qq in ipairs(testOrder) do
                if qq == self.NoirQuality then slot = i - 1 break end
            end
            GetDB().pos = { point = point, relPoint = relPoint or point,
                x = x or 0, y = (y or 0) - slot * TestSlotStep(GetDB()) }
            if anchor then RestorePosition(anchor) end
            LayoutTestFrames()
            Print(L.posTaken)
        end
    end)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(42, 42)
    icon:SetPoint("LEFT", f, "LEFT", 12, 8)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Gem_Amethyst_01")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 10, 14)
    f.NoirTitle = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("LEFT", icon, "RIGHT", 10, -2)
    sub:SetText(L.testSub)

    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetSize(300, 10)
    bar:SetPoint("BOTTOM", f, "BOTTOM", 0, 34)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.45, 0.1, 0.6, 1)
    bar:SetMinMaxValues(0, 30)
    bar:SetValue(30)
    f.NoirBar = bar

    -- The original roll window uses symbol buttons (Martin): dice
    -- for Need, a gold coin for Greed, the red sign for Pass. Our
    -- test buttons get the same symbols: word shifted a bit left,
    -- symbol on the right, slightly larger than the button itself.
    local CHOICE_ICONS = {
        need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
        greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
        pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
    }

    local function MakeButton(text, x, choice)
        -- 0.30.27: same grey recipe as the real own buttons
        -- (0.30.26) - the test preview must show what the
        -- real window will look like, red template included.
        local b = CreateFrame("Button", nil, f)
        b:SetSize(86, 22)
        b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 8)
        -- 0.30.29: same bevel as the real buttons.
        StyleRollButton3D(b)
        local iconPath = CHOICE_ICONS[choice]
        local fs = b:CreateFontString(nil, "OVERLAY",
            "GameFontNormal")
        fs:SetPoint("LEFT", b, "LEFT", 7, 0)
        fs:SetPoint("RIGHT", b, "RIGHT", iconPath and -32 or -7, 0)
        if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
        fs:SetText(text)
        if iconPath then
            local icon = b:CreateTexture(nil, "OVERLAY")
            icon:SetSize(28, 28)
            icon:SetPoint("RIGHT", b, "RIGHT", -3, 0)
            icon:SetTexture(iconPath)
        end
        b:SetScript("OnClick", function()
            -- The click counts as the player's own choice, so the
            -- counter badges can be tried out solo.
            if not f.NoirData then f.NoirData = NewRollData() end
            AddChoice(f.NoirData, (UnitName and UnitName("player")) or "You", choice)
            UpdateBadges(f)
            if choice == "pass" then
                Print(L.testPassed)
            else
                local roll = math.random(1, 100)
                Print(string.format(L.testRolled, text, roll))
            end
        end)
        return b
    end

    f.DiceButton = MakeButton(L.need, 18, "need")
    f.GreedButton = MakeButton(L.greed, 127, "greed")
    f.PassButton = MakeButton(L.pass, 236, "pass")

    f:SetScript("OnUpdate", function(self, elapsed)
        self.NoirTimeLeft = (self.NoirTimeLeft or 30) - elapsed
        if self.NoirTimeLeft <= 0 then
            HideTestFrame(self.NoirQuality)
            Print(string.format(L.testExpired, QualityName(self.NoirQuality)))
        elseif self.NoirBar then
            self.NoirBar:SetValue(self.NoirTimeLeft)
        end
    end)

    return f
end

local function ShowTestFrame(q)
    local db = GetDB()
    local f = testFrames[q]
    if not f then
        f = CreateTestFrame(q)
        testFrames[q] = f
    end
    f:SetScale(db.scale)
    SetFrameQuality(f, q)
    local r, g, b = GetQualityColor(q)
    if f.NoirTitle then
        f.NoirTitle:SetText(string.format("|cff%02x%02x%02x" .. L.itemName .. "|r",
            math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)))
    end
    if f.NoirBar then
        local mr, mg, mb = GetTimerBarColor(q)
        f.NoirBar:SetStatusBarColor(mr, mg, mb)
        f.NoirBar:SetValue(30)
    end
    local border = EnsureBorder(f)
    local art = EnsureArtwork(f)
    if db.border then
        border:Show()
        if art then art:Show() end
        if f.NoirAccent then f.NoirAccent:Show() end
    else
        border:Hide()
        if art then art:Hide() end
        if f.NoirAccent then f.NoirAccent:Hide() end
    end
    f.NoirData = NewRollData()
    EnsureBadges(f)
    UpdateBadges(f)
    f.NoirTimeLeft = 30
    local open = false
    for _, qq in ipairs(testOrder) do
        if qq == q then open = true break end
    end
    if not open then table.insert(testOrder, q) end
    f:Show()
    LayoutTestFrames()
    Print(string.format(L.testOpened, QualityName(q)))
    if db.locked then
        Print(L.posLockedHint)
    end
end

local function ToggleTestFrame(q)
    local f = testFrames[q]
    if f and f:IsShown() then
        HideTestFrame(q)
    else
        ShowTestFrame(q)
    end
end

local function ShowTestRoll()
    ShowTestFrame(GetDB().testQuality or 4)
end

local function HideTestRoll()
    local open = {}
    for i, q in ipairs(testOrder) do open[i] = q end
    for _, q in ipairs(open) do HideTestFrame(q) end
end

-- ---------- Settings panel (Interface > AddOns) ----------
-- This client uses the modern Settings system (like the other addons in
-- Martin's list), not only the old InterfaceOptions system. We register
-- with BOTH, and the panel itself is built only from plain buttons, so a
-- missing slider/checkbox template cannot kill the whole panel.

local optionsPanel = nil

local function RegisterOptionsPanel(panel)
    local registered = false
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, panel.name)
        if ok and category then
            pcall(Settings.RegisterAddOnCategory, category)
            panel.NoirCategory = category
            registered = true
        end
    end
    if not registered and InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, panel)
        registered = true
    end
    return registered
end

local function OpenOptions()
    if optionsPanel then
        if Settings and Settings.OpenToCategory and optionsPanel.NoirCategory then
            local id = optionsPanel.NoirCategory:GetID()
            if id then
                Settings.OpenToCategory(id)
                return
            end
        end
        if Settings and Settings.OpenToCategory then
            local ok = pcall(Settings.OpenToCategory, "NoirLootUp")
            if ok then return end
        end
        if InterfaceOptionsFrame_OpenToCategory then
            InterfaceOptionsFrame_OpenToCategory(optionsPanel)
            InterfaceOptionsFrame_OpenToCategory(optionsPanel)
        end
    end
end

-- Hide the game's own level-up display (Martin's wish: it
-- sits mid-screen and overlaps our banner). While our
-- level-up banner option is on, the game display is hidden
-- the moment it tries to show; switching our banner off
-- brings the game's display back.
-- The first version ran only once, at PLAYER_LEVEL_UP, set
-- its "installed" flag BEFORE the hooks and swallowed their
-- errors - Martin's real level-up test on 2026-12-26 showed
-- the game display anyway. Now (0.30.34): hooks are
-- installed early (ADDON_LOADED / PLAYER_LOGIN), retried on
-- every later ADDON_LOADED (the Blizzard display can load
-- late), each hook's success is recorded in its own flag,
-- and a short watcher re-checks for 8 seconds after every
-- level-up.
local function SuppressGameLevelDisplay()
    local f = _G.LevelUpDisplay
    if not f then return end
    if not f.NoirHookOnShow and f.HookScript then
        local okHook = pcall(f.HookScript, f, "OnShow",
            function(self)
                if GetDB().levelUp then self:Hide() end
            end)
        if okHook then f.NoirHookOnShow = true end
    end
    if not f.NoirHookShow and hooksecurefunc and f.Show then
        local okHook = pcall(hooksecurefunc, f, "Show",
            function(self)
                if GetDB().levelUp then self:Hide() end
            end)
        if okHook then f.NoirHookShow = true end
    end
    if f.NoirHookOnShow or f.NoirHookShow then
        f.NoirSuppressed = true
    end
    if GetDB().levelUp and f.IsShown and f:IsShown() then
        f:Hide()
    end
end

-- 0.30.34: after a level-up, watch the game display for
-- 8 seconds (0.2 s steps, 40 ticks, then the chain ends on
-- its own - no permanent OnUpdate): it may only be created
-- or shown a moment after PLAYER_LEVEL_UP fired.
local levelWatchTicks = 0
local function WatchGameLevelDisplay()
    SuppressGameLevelDisplay()
    levelWatchTicks = levelWatchTicks + 1
    if levelWatchTicks < 40 and C_Timer and C_Timer.After then
        C_Timer.After(0.2, WatchGameLevelDisplay)
    end
end
local function StartLevelDisplayWatch()
    levelWatchTicks = 0
    if C_Timer and C_Timer.After then
        C_Timer.After(0.2, WatchGameLevelDisplay)
    else
        SuppressGameLevelDisplay()
    end
end

local ApplyMinimapButtonVisibility -- forward declaration; defined with the minimap button below
local ShowLevelUp -- forward declaration; defined with the level-up banner below
local SetBannerPin -- forward declaration; defined with the level-up banner below

local function CreateOptionsPanel()
    if optionsPanel then
        return optionsPanel
    end

    local panel = CreateFrame("Frame", "NoirLootUpOptionsPanel")
    panel.name = "NoirLootUp"
    optionsPanel = panel

    -- Scrollable content (Martin): everything below lives in a
    -- scroll child, so he can scroll down and enjoy the full
    -- portrait at the bottom. Falls back to the plain panel if
    -- the scroll template is unavailable on this client.
    local content = panel
    local okScroll, scrollFrame = pcall(CreateFrame, "ScrollFrame",
        "NoirLootUpOptionsScroll", panel, "UIPanelScrollFrameTemplate")
    if okScroll and scrollFrame then
        scrollFrame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -6)
        scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 6)
        if scrollFrame.EnableMouseWheel then scrollFrame:EnableMouseWheel(true) end
        local child = CreateFrame("Frame", nil, scrollFrame)
        child:SetSize(560, 1041)
        scrollFrame:SetScrollChild(child)
        content = child
    end

    local title = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -16)
    title:SetText("NoirLootUp")

    local subtitle = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    subtitle:SetText(L.subtitle)

    -- Grey buttons (0.25.0, Martin's screenshot): the client's
    -- red button template is replaced by a plain dark grey
    -- button with a light edge, like the rest of the panel.
    local function MakeButton(parent, text, width, x, y, onClick)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(width, 26)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(b)
        if bg.SetColorTexture then bg:SetColorTexture(0.16, 0.15, 0.14, 1) end
        if b.SetBackdrop then
            pcall(b.SetBackdrop, b, {
                edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
            })
            if b.SetBackdropBorderColor then
                b:SetBackdropBorderColor(0.45, 0.43, 0.40, 1)
            end
        end
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("CENTER", b, "CENTER", 0, 0)
        fs:SetText(text)
        b.NoirText = fs
        b.SetText = function(self, t)
            if self.NoirText then self.NoirText:SetText(t) end
        end
        b:GetScript("OnEnter")
        b:SetScript("OnEnter", function()
            if bg.SetColorTexture then bg:SetColorTexture(0.24, 0.23, 0.21, 1) end
        end)
        b:SetScript("OnLeave", function()
            if bg.SetColorTexture then bg:SetColorTexture(0.16, 0.15, 0.14, 1) end
        end)
        b:SetScript("OnClick", onClick)
        return b
    end

    -- 0.24.0 (Martin's screenshot): the panel is rebuilt like a
    -- classic options page - a calm dark grey backdrop instead of
    -- the client's reddish tint, gold labels on the left,
    -- checkboxes on the right, and two sections: the loot window
    -- and the level-up banner. The banner gets the loot window's
    -- position treatment too: unlock it, drag it, lock it again;
    -- its reset returns it to the standard point at the top.
    local panelBg = panel:CreateTexture(nil, "BACKGROUND")
    if panelBg.SetColorTexture then
        panelBg:SetColorTexture(0.075, 0.07, 0.065, 1)
    end
    panelBg:SetAllPoints(panel)

    local function MakeLabel(text, x, y)
        local t = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
        t:SetText(text)
        return t
    end

    local function MakeSection(text, y)
        local t = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        t:SetPoint("TOPLEFT", content, "TOPLEFT", 16, y)
        t:SetText(text)
        if t.SetTextColor then t:SetTextColor(0.96, 0.94, 0.89) end
        return t
    end

    local function MakeCenterValue(x, y, w)
        local t = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
        t:SetWidth(w)
        if t.SetJustifyH then t:SetJustifyH("CENTER") end
        return t
    end

    local checkRefs = {}
    local function MakeCheck(labelText, y, getFn, setFn)
        MakeLabel(labelText, 16, y - 4)
        local ok, cb = pcall(CreateFrame, "CheckButton", nil, content,
            "UICheckButtonTemplate")
        if ok and cb then
            cb:SetSize(26, 26)
            cb:SetPoint("TOPLEFT", content, "TOPLEFT", 270, y)
            cb:SetScript("OnClick", function(self)
                setFn(self:GetChecked() and true or false)
            end)
            checkRefs[#checkRefs + 1] = { box = cb, get = getFn }
        else
            local b = MakeButton(content, "", 60, 270, y, function()
                setFn(not getFn())
            end)
            checkRefs[#checkRefs + 1] = { box = b, get = getFn, fallback = true }
        end
    end

    local function RefreshChecks()
        for _, r in ipairs(checkRefs) do
            if r.fallback then
                r.box:SetText(r.get() and "[x]" or "[ ]")
            elseif r.box.SetChecked then
                r.box:SetChecked(r.get())
            end
        end
    end

    -- ----- Section: loot window -----
    MakeSection(L.sectionLoot, -64)

    MakeCheck(L.optGothic, -100, function() return GetDB().border end, function(v)
        GetDB().border = v
        ApplyStyle()
        Print(v and L.frameOn or L.frameOff)
    end)
    MakeCheck(L.optButtons, -134, function() return GetDB().ownButtons end, function(v)
        GetDB().ownButtons = v
        ApplyStyle()
        Print(v and L.ownButtonsOn or L.ownButtonsOff)
    end)
    MakeCheck(L.optLock, -168, function() return GetDB().locked end, function(v)
        local db = GetDB()
        db.locked = v
        if v then
            local anchor = GetAnchorFrame()
            if anchor then SavePosition(anchor) end
            Print(L.posLocked)
        else
            Print(L.posUnlockedDrag)
        end
    end)

    MakeLabel(L.frameStyle, 16, -206)
    local styleValue = MakeCenterValue(306, -236, 164)
    local function RefreshStyle()
        styleValue:SetText(GetDB().artStyle == "slim" and L.slimFrame or L.fullFrame)
    end
    local function CycleStyle()
        local db = GetDB()
        db.artStyle = (db.artStyle == "slim") and "full" or "slim"
        ApplyStyle()
        RefreshStyle()
        Print(string.format(L.styleSimple, db.artStyle))
    end
    MakeButton(content, "<", 30, 270, -232, CycleStyle)
    MakeButton(content, ">", 30, 476, -232, CycleStyle)

    -- 0.30.30: spacing slider (Martin's wish) - one control
    -- for the distance between all stacked windows, real and
    -- test alike. Hand-built like everything in this panel
    -- (no slider template): a track, a draggable thumb and
    -- the value underneath. Range 0-100 extra units over the
    -- game's own stack distance.
    MakeLabel(L.stackGap or "Window Spacing: ", 16, -276)
    local gapTrack = CreateFrame("Frame", nil, content)
    gapTrack:SetPoint("TOPLEFT", content, "TOPLEFT", 270, -272)
    gapTrack:SetSize(200, 10)
    local gapTrackBg = gapTrack:CreateTexture(nil, "BACKGROUND")
    gapTrackBg:SetAllPoints(gapTrack)
    if gapTrackBg.SetColorTexture then
        gapTrackBg:SetColorTexture(0.10, 0.095, 0.09, 1)
    end
    if gapTrack.SetBackdrop then
        pcall(gapTrack.SetBackdrop, gapTrack, {
            edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        if gapTrack.SetBackdropBorderColor then
            gapTrack:SetBackdropBorderColor(0.45, 0.43, 0.40, 1)
        end
    end
    local gapValue = MakeCenterValue(270, -300, 200)
    local gapThumb = CreateFrame("Button", nil, content)
    gapThumb:SetSize(16, 22)
    local gapThumbBg = gapThumb:CreateTexture(nil, "BACKGROUND")
    gapThumbBg:SetAllPoints(gapThumb)
    if gapThumbBg.SetColorTexture then
        gapThumbBg:SetColorTexture(0.35, 0.33, 0.31, 1)
    end
    if gapThumb.SetBackdrop then
        pcall(gapThumb.SetBackdrop, gapThumb, {
            edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        if gapThumb.SetBackdropBorderColor then
            gapThumb:SetBackdropBorderColor(0.60, 0.57, 0.53, 1)
        end
    end
    local GAP_MIN, GAP_MAX, GAP_SPAN = 0, 100, 184
    local function PlaceGapThumb(v)
        local frac = (v - GAP_MIN) / (GAP_MAX - GAP_MIN)
        gapThumb:ClearAllPoints()
        gapThumb:SetPoint("TOPLEFT", content, "TOPLEFT",
            270 + frac * GAP_SPAN, -266)
    end
    local function SetGap(v)
        v = math.max(GAP_MIN, math.min(GAP_MAX,
            math.floor(v + 0.5)))
        GetDB().stackGap = v
        gapValue:SetText(tostring(v))
        PlaceGapThumb(v)
        ApplyStyle()
        LayoutTestFrames()
    end
    local function RefreshGap()
        local v = EffectiveStackGap(GetDB())
        gapValue:SetText(tostring(v))
        PlaceGapThumb(v)
    end
    gapThumb:RegisterForDrag("LeftButton")
    gapThumb:SetScript("OnDragStart", function(self)
        self.NoirGapDrag = true
    end)
    gapThumb:SetScript("OnDragStop", function(self)
        self.NoirGapDrag = false
    end)
    gapThumb:SetScript("OnUpdate", function(self)
        if not self.NoirGapDrag then return end
        local left = gapTrack.GetLeft and gapTrack:GetLeft()
        if not left then return end
        local cursorX = GetCursorPosition() /
            (UIParent:GetEffectiveScale() or 1)
        local frac = (cursorX - left - 8) / GAP_SPAN
        SetGap(GAP_MIN + frac * (GAP_MAX - GAP_MIN))
    end)
    RefreshGap()

    MakeButton(content, L.resetPosition, 220, 16, -336, function()
        GetDB().pos = nil
        ApplyStyle()
        Print(L.posReset)
    end)

    MakeLabel(L.testRollLabel, 16, -376)
    local testQualities = { 2, 3, 4, 5 }
    for i, q in ipairs(testQualities) do
        local col = i - 1
        local r, g, b = GetQualityColor(q)
        local label = string.format("|cff%02x%02x%02x%s|r",
            math.floor(r * 255), math.floor(g * 255), math.floor(b * 255),
            QUALITY_NAMES[q] or "?")
        MakeButton(content, label, 96, 16 + col * 102, -398, function()
            GetDB().testQuality = q
            ToggleTestFrame(q)
        end)
    end

    -- ----- Section: level-up banner -----
    MakeSection(L.sectionLevel, -450)

    MakeCheck(L.optBanner, -486, function() return GetDB().levelUp end, function(v)
        GetDB().levelUp = v
        Print(v and L.levelUpOn or L.levelUpOff)
    end)
    MakeCheck(L.optLock, -520, function() return GetDB().bannerLocked ~= false end, function(v)
        GetDB().bannerLocked = v
        if SetBannerPin then SetBannerPin(not v) end
        Print(v and L.bannerPosSaved or L.bannerDragHint)
    end)

    MakeButton(content, L.optBannerReset, 280, 16, -556, function()
        GetDB().bannerPos = nil
        Print(L.bannerPosReset)
    end)
    MakeButton(content, L.levelTestA, 150, 16, -592, function()
        ShowLevelUp((UnitLevel and UnitLevel("player")) or 60)
    end)

    -- ----- Section: debug (0.28.1) -----
    MakeSection(L.sectionDebug, -634)
    MakeCheck(L.optCollect, -670, function() return GetDB().collectDebug end, function(v)
        GetDB().collectDebug = v
    end)
    -- 0.30.34 (Martin's wish): the minimap button can be
    -- hidden right here; the panel itself stays reachable
    -- via Esc > Options > AddOns and /nlf options.
    MakeCheck(L.showMinimap, -704, function() return GetDB().showMinimapButton ~= false end, function(v)
        GetDB().showMinimapButton = v
        if ApplyMinimapButtonVisibility then
            ApplyMinimapButtonVisibility()
        end
    end)

    local endY = -744

    local hint = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", content, "TOPLEFT", 16, endY - 16)
    hint:SetText(L.hint)

    -- Lilly's portrait (Martin): her picture below the buttons,
    -- immortalized in the menu - the queen watches over her addon.
    local portrait = content:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(500, 500)
    portrait:SetPoint("TOPLEFT", content, "TOPLEFT", 16, endY - 56)
    portrait:SetTexture("Interface\\AddOns\\NoirLootUp\\Textures\\LillyPortrait")

    -- Creator credit (Martin): right-aligned under the picture.
    local credit = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    credit:SetPoint("TOPRIGHT", content, "TOPLEFT", 516, endY - 56 - 500 - 14)
    if credit.SetJustifyH then credit:SetJustifyH("RIGHT") end
    credit:SetText("|cff9e9e9ecreated by |r|cff9e59ebTristan_van_Mecklenburg|r")

    if content ~= panel then
        content:SetSize(560, -(endY - 56 - 500 - 14) + 44)
    end

    panel:SetScript("OnShow", function()
        RefreshChecks()
        RefreshStyle()
        RefreshGap()
    end)
    RefreshChecks()
    RefreshStyle()
    RefreshGap()

    RegisterOptionsPanel(panel)
    return panel
end


-- ---------- Level-up banner ----------
-- The banner's home: Martin's saved point, or the standard
-- point at the top of the screen (0.20.0). The glide-out at the
-- end of a show just lifts the saved point by 70 for a second.
local function BannerBasePoint()
    local bp = GetDB().bannerPos
    if bp and bp.point then
        return bp.point, bp.relPoint or bp.point, bp.x or 0, bp.y or 0
    end
    return "TOP", "TOP", 0, -150
end

local function ApplyBannerAnchor(f, yOverride)
    local ap, arp, ax, ay = BannerBasePoint()
    if yOverride then ay = yOverride end
    local sig = ap .. "|" .. arp .. "|" .. tostring(ax) .. "|" .. tostring(ay)
    if f.NoirAnchorSig ~= sig then
        f.NoirAnchorSig = sig
        f:ClearAllPoints()
        f:SetPoint(ap, UIParent, arp, ax, ay)
    end
end
-- Martin's idea (19.12.): when he levels up, a dark gothic
-- jingle sounds (Sounds/LevelUp.mp3, shipped with the addon)
-- and the Noir frame fades in at the screen centre with the
-- new level in big purple letters, then fades out again.
-- Toggle and test button live in the options panel.
local levelBanner = nil

local function EnsureLevelBanner()
    if levelBanner then return levelBanner end
    local f = CreateFrame("Frame", "NoirLootUpLevelBanner", UIParent)
    f:SetSize(684, 240)
    -- 0.20.1 (Martin): the whole banner proportionally a bit
    -- smaller - one scale for frame, Lilly and text alike.
    -- 0.20.2: still too big for him - down to 0.70.
    if f.SetScale then f:SetScale(0.70) end
    -- 0.20.0 (Martin): the banner moves up to the top edge of the
    -- screen, so it covers as little of the fight as possible.
    -- Top gap 150 (0.20.2): the artwork is much taller than the
    -- banner itself and overhangs its top edge by ~109 - with
    -- only 90 the frame's top ornaments poked off the screen.
    f:SetPoint("TOP", UIParent, "TOP", 0, -150)
    if f.SetFrameStrata then f:SetFrameStrata("HIGH") end
    if f.EnableMouse then f:EnableMouse(false) end
    -- Dragging for the position mode (0.24.0): the banner only
    -- takes the mouse while it is unlocked in the options; the
    -- drag scripts save the dropped point like the loot window.
    if f.SetMovable then pcall(f.SetMovable, f, true) end
    if f.RegisterForDrag then pcall(f.RegisterForDrag, f, "LeftButton") end
    f:SetScript("OnDragStart", function(self)
        if self.NoirPin then pcall(self.StartMoving, self) end
    end)
    f:SetScript("OnDragStop", function(self)
        pcall(self.StopMovingOrSizing, self)
        if self.NoirPin and self.GetPoint then
            local p, _, rp, x, y = self:GetPoint(1)
            if p then
                GetDB().bannerPos = { point = p, relPoint = rp or p, x = x or 0, y = y or 0 }
            end
        end
    end)
    -- Dark plaque behind the artwork, so the text stays readable
    -- even where the frame art has its transparent middle.
    -- Sizing history (Martin's green-screen tests): banner-sized
    -- (0.20.1) left the game world shining through the frame's
    -- feathered inner edges; artwork-sized (0.20.2, 873x437) made
    -- the plaque stick out beyond the frame as a dark slab. The
    -- middle way (0.20.3): the banner rect plus a 20-unit outset
    -- on every side - enough to back the frame's soft inner
    -- edge, far inside the artwork's outer silhouette.
    local bg = f:CreateTexture(nil, "BACKGROUND")
    if bg.SetColorTexture then bg:SetColorTexture(0.02, 0.015, 0.04, 0.88) end
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", -20, 20)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 20, -20)
    -- The FULL artwork at banner size (Martin): the big wide
    -- frame, demon head and all, in its native 2:1 shape.
    local art = f:CreateTexture(nil, "ARTWORK")
    art:SetTexture("Interface\\AddOns\\NoirLootUp\\Textures\\GothicFrameArt")
    -- Same opening fit as the roll windows (0.17.2): the artwork's
    -- transparent opening is scaled onto the banner, so the frame
    -- bands sit on the banner's edges instead of the whole texture
    -- being squeezed into it (Martin: "der Rahmen ist nicht ganz
    -- da"). The accent layer (the coloured gems) was missing on
    -- the banner entirely - added, in epic purple.
    local bst = ART_STYLES.full
    local btw = 684 / bst.openW
    local bth = 240 / bst.openH
    art:ClearAllPoints()
    art:SetPoint("CENTER", f, "CENTER",
        -(bst.openCX - 0.5) * btw, (bst.openCY - 0.5) * bth)
    art:SetSize(btw, bth)
    -- Glow layer (0.21.0, Martin): a soft halo under the crisp
    -- accent gems, ADD-blended, in the player's class colour
    -- (set in ShowLevelUp); the OnUpdate below lets it breathe
    -- gently. 0.21.2 fix: the first version scaled the accent
    -- texture up by 4.5% - gems far from the centre shifted
    -- visibly and doubled (Martin's screenshot). Now it uses a
    -- dedicated pre-blurred glow texture at EXACTLY the accent's
    -- size and position, so every halo sits on its own gem.
    local bglow = f:CreateTexture(nil, "ARTWORK")
    if bglow.SetDrawLayer then bglow:SetDrawLayer("ARTWORK", 1) end
    bglow:SetTexture("Interface\\AddOns\\NoirLootUp\\Textures\\GothicFrameArtGlow")
    if bglow.SetBlendMode then bglow:SetBlendMode("ADD") end
    bglow:ClearAllPoints()
    bglow:SetPoint("CENTER", f, "CENTER",
        -(bst.openCX - 0.5) * btw, (bst.openCY - 0.5) * bth)
    bglow:SetSize(btw, bth)
    if bglow.SetVertexColor then bglow:SetVertexColor(0.64, 0.21, 0.93) end
    f.NoirGlow = bglow
    local bacc = f:CreateTexture(nil, "ARTWORK")
    if bacc.SetDrawLayer then bacc:SetDrawLayer("ARTWORK", 2) end
    bacc:SetTexture("Interface\\AddOns\\NoirLootUp\\Textures\\GothicFrameArtAccent")
    bacc:ClearAllPoints()
    bacc:SetPoint("CENTER", f, "CENTER",
        -(bst.openCX - 0.5) * btw, (bst.openCY - 0.5) * bth)
    bacc:SetSize(btw, bth)
    if bacc.SetVertexColor then bacc:SetVertexColor(0.64, 0.21, 0.93) end
    f.NoirAccent = bacc
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if label.SetFont then
        pcall(label.SetFont, label, "Fonts\\FRIZQT__.TTF", 34, "OUTLINE")
    end
    label:SetPoint("CENTER", f, "CENTER", 0, 40)
    label:SetTextColor(0.85, 0.65, 1.0)
    if label.SetShadowOffset then label:SetShadowOffset(2, -2) end
    if label.SetShadowColor then label:SetShadowColor(0, 0, 0, 1) end
    f.NoirLabel = label
    -- Middle line (0.19.0, Martin): only the word
    -- "Gratulation", a bit bigger; the journey sentence
    -- stays small underneath.
    -- Font history: 0.21.3 tried a real blackletter
    -- (UnifrakturMaguntia) in capitals - Martin could not read
    -- it. He compared six gothic fonts in a preview sheet and
    -- picked Cinzel Decorative (0.21.4): engraved, gothic, but
    -- readable. The word stands in normal case again, one size
    -- bigger, and the journey sentence below shares the font.
    -- The font sits on the strings themselves, so every
    -- language looks alike. Falls back to FRIZQT if the font
    -- cannot load.
    local subTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if subTitle.SetFont then
        local okF, resF = false, false
        if CLIENT_LOCALE ~= "ruRU" then
            okF, resF = pcall(subTitle.SetFont, subTitle,
                "Interface\\AddOns\\NoirLootUp\\Fonts\\CinzelDecorative.ttf", 33, "")
        end
        if not (okF and resF ~= false) then
            pcall(subTitle.SetFont, subTitle, "Fonts\\FRIZQT__.TTF", 20, "")
        end
    end
    subTitle:SetPoint("CENTER", f, "CENTER", 0, -12)
    subTitle:SetTextColor(0.93, 0.88, 0.97)
    if subTitle.SetShadowOffset then subTitle:SetShadowOffset(1, -1) end
    if subTitle.SetShadowColor then subTitle:SetShadowColor(0, 0, 0, 1) end
    f.NoirSubTitle = subTitle
    -- A small warm congratulation under the level (Martin), in
    -- the client's language like everything else in the addon.
    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if sub.SetFont then
        -- 0.21.4 (Martin): the sentence shares the Cinzel
        -- Decorative font with the word above it.
        local okS, resS = false, false
        if CLIENT_LOCALE ~= "ruRU" then
            okS, resS = pcall(sub.SetFont, sub,
                "Interface\\AddOns\\NoirLootUp\\Fonts\\CinzelDecorative.ttf", 17, "")
        end
        if not (okS and resS ~= false) then
            pcall(sub.SetFont, sub, "Fonts\\FRIZQT__.TTF", 15, "")
        end
    end
    sub:SetWidth(620)
    if sub.SetJustifyH then sub:SetJustifyH("CENTER") end
    sub:SetPoint("CENTER", f, "CENTER", 0, -52)
    sub:SetTextColor(0.93, 0.88, 0.97)
    if sub.SetShadowOffset then sub:SetShadowOffset(1, -1) end
    if sub.SetShadowColor then sub:SetShadowColor(0, 0, 0, 1) end
    f.NoirSub = sub
    -- Lilly herself at the frame (0.17.0, Martin's idea): a real
    -- cutout of the menu portrait (alpha channel, no background).
    -- 0.18.0: glide is the only animation - the flipbook variant
    -- only wobbled (Martin's verdict after testing both), so it
    -- was removed. And she is bigger now (248 instead of 168):
    -- the banner had plenty of empty space.
    local figA = f:CreateTexture(nil, "OVERLAY")
    -- 0.19.0 (Martin): the full-body Lilly from his portrait
    -- wallpaper (cathedral gown), cut out with alpha. She
    -- stands tall: 320 high, towering over the banner's top.
    figA:SetSize(205, 320)
    figA:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 10, -10)
    figA:SetTexture("Interface\\AddOns\\NoirLootUp\\Textures\\LillyFull")
    figA:SetTexCoord(0.1787, 0.8203, 0, 1)
    figA:Hide()
    f.NoirFigA = figA
    f.NoirAge = 0
    f:SetAlpha(0)
    f:SetScript("OnUpdate", function(self, elapsed)
        self.NoirAge = (self.NoirAge or 0) + (elapsed or 0)
        local age = self.NoirAge
        -- Gem glow breathing (0.21.0): the halo under the accent
        -- gems swells and settles in a slow rhythm.
        if self.NoirGlow then
            self.NoirGlow:SetAlpha(0.62 + 0.30 * math.sin(age * 2.4))
        end
        if self.NoirPin then
            -- Position mode (0.24.0): stand still at the chosen
            -- anchor, fully visible, waiting to be dragged.
            self:SetAlpha(1)
            ApplyBannerAnchor(self)
            return
        end
        -- Figure animation: glide slides in, then sways gently.
        if self.NoirFigA then
            local slide = 0
            if age < 0.7 then
                local k = 1 - age / 0.7
                slide = 46 * k * k
            end
            self.NoirFigA:ClearAllPoints()
            self.NoirFigA:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT",
                10 + slide + math.sin(age * 2.0) * 3,
                -10 + math.cos(age * 1.6) * 2)
        end
        if age < 0.4 then
            self:SetAlpha(age / 0.4)
        elseif age < 9.0 then
            self:SetAlpha(1)
        elseif age < 10.0 then
            self:SetAlpha(1 - (age - 9.0) / 1.0)
        else
            self:Hide()
        end
        -- Slide out upward while fading (0.20.0, Martin): during
        -- the last second the banner glides 70 px up as it fades.
        -- 0.20.1: the whole show runs 10 s instead of 8 (Martin:
        -- two seconds longer, closer to the 12 s sound).
        local _, _, _, baseY = BannerBasePoint()
        local yOff = baseY
        if age >= 9.0 and age < 10.0 then
            yOff = baseY + 70 * ((age - 9.0) / 1.0)
        end
        ApplyBannerAnchor(self, yOff)
    end)
    f:Hide()
    levelBanner = f
    return f
end

-- The player's own class colour for the banner gems (0.21.0,
-- Martin): mage light blue, warlock purple, priest white,
-- hunter green ... - the standard RAID_CLASS_COLORS, with
-- CUSTOM_CLASS_COLORS winning where another addon defines them.
local function PlayerClassColor(overrideToken)
    local token = overrideToken
    if not token and UnitClassBase then
        local ok, t = pcall(UnitClassBase, "player")
        if ok then token = t end
    end
    if not token and UnitClass then
        local ok, _, t = pcall(UnitClass, "player")
        if ok then token = t end
    end
    local cc = token and ((_G.CUSTOM_CLASS_COLORS and _G.CUSTOM_CLASS_COLORS[token])
        or (_G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[token]))
    if cc then return cc.r, cc.g, cc.b end
    return 0.64, 0.21, 0.93 -- epic purple fallback
end

ShowLevelUp = function(level, classToken)
    local f = EnsureLevelBanner()
    local cr, cg, cb = PlayerClassColor(classToken)
    if f.NoirAccent and f.NoirAccent.SetVertexColor then
        f.NoirAccent:SetVertexColor(cr, cg, cb)
    end
    if f.NoirGlow and f.NoirGlow.SetVertexColor then
        f.NoirGlow:SetVertexColor(cr * 0.85, cg * 0.85, cb * 0.85)
    end
    local word = _G.LEVEL or "Level"
    f.NoirLabel:SetText(word .. " " .. tostring(level or "?"))
    -- 0.21.5 (Martin): both lines in real capitals. In Cinzel
    -- Decorative the long swash lines live in the UPPERCASE
    -- glyphs; its lowercase letters are plain small forms by
    -- design - with normal case (0.21.4) the banner lost the
    -- swashes his preview sheet showed (that sheet was set in
    -- capitals). Capitals in this font stay perfectly readable,
    -- unlike the fraktur from 0.21.3.
    if f.NoirSubTitle then f.NoirSubTitle:SetText(string.upper(L.levelCongratsWord or "")) end
    if f.NoirSub then f.NoirSub:SetText(string.upper(L.levelCongrats or "")) end
    if f.NoirFigA then f.NoirFigA:Show() end
    if f.NoirPin then
        -- Position mode (0.24.0): refresh the look, stay put -
        -- no restart of the show and no sound.
        f:SetAlpha(1)
        f:Show()
        return
    end
    f.NoirAge = 0
    f:SetAlpha(0)
    f:Show()
    if PlaySoundFile then
        pcall(PlaySoundFile, "Interface\\AddOns\\NoirLootUp\\Sounds\\LevelUp.mp3")
    end
end

-- Position mode for the banner (0.24.0, Martin): unlocking the
-- banner position in the options pins the banner on screen,
-- fully visible and draggable; locking it again hides it and
-- keeps the saved point. Mirrors the loot window's handling.
SetBannerPin = function(on)
    local f = EnsureLevelBanner()
    if on then
        f.NoirPin = true
        if f.EnableMouse then f:EnableMouse(true) end
        ShowLevelUp((UnitLevel and UnitLevel("player")) or 60)
    else
        f.NoirPin = false
        if f.EnableMouse then f:EnableMouse(false) end
        f:Hide()
    end
end

-- ---------- Minimap button (0.26.0) ----------
-- One button so testers never need a slash command: left click
-- opens the options, right click prints the debug block (the
-- same output as /nlf debug, still the only chat output and
-- only on this explicit click). Dragging moves it around the
-- minimap, the angle is saved. The clicks go through the
-- global slash handler, so nothing here depends on the
-- definition order of the options or debug code.

local minimapButton
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function PositionMinimapButton()
    if not minimapButton then return end
    local angle = math.rad(GetDB().minimapAngle or 205)
    -- 0.30.34: the radius follows the real minimap size
    -- (half its width plus a small margin) instead of the
    -- fixed 80, which put the button ON a larger minimap
    -- instead of at its edge (Martin's report, 2026-12-26).
    local radius = 80
    if Minimap and Minimap.GetWidth then
        local okW, w = pcall(Minimap.GetWidth, Minimap)
        if okW and type(w) == "number" and w > 0 then
            radius = w / 2 + 6
        end
    end
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(angle) * radius, math.sin(angle) * radius)
end

-- 0.30.34 (forward-declared above, by the options panel):
-- show or hide the minimap button per db.showMinimapButton
-- (nil/true = shown). Applies live, no reload.
ApplyMinimapButtonVisibility = function()
    if not minimapButton then return end
    if GetDB().showMinimapButton == false then
        minimapButton:Hide()
    else
        PositionMinimapButton()
        minimapButton:Show()
    end
end

local function CreateMinimapButton()
    if minimapButton or not Minimap then return end
    local b = CreateFrame("Button", "NoirLootUpMinimapButton", Minimap)
    b:SetWidth(32)
    b:SetHeight(32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Dice-Up")
    icon:SetWidth(20)
    icon:SetHeight(20)
    icon:SetPoint("CENTER", b, "CENTER", 0, 1)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(54)
    border:SetHeight(54)
    border:SetPoint("TOPLEFT", b, "TOPLEFT")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(_, button)
        if SlashCmdList and SlashCmdList["NOIRLOOT"] then
            if button == "RightButton" then
                SlashCmdList["NOIRLOOT"]("debug")
            else
                SlashCmdList["NOIRLOOT"]("options")
            end
        end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            if mx and cx then
                GetDB().minimapAngle =
                    math.deg(atan2(cy / scale - my, cx / scale - mx))
                PositionMinimapButton()
            end
        end)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    b:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("NoirLootUp")
            GameTooltip:AddLine("Left click: Options", 0.8, 0.8, 0.8)
            GameTooltip:AddLine("Right click: Debug", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    minimapButton = b
    PositionMinimapButton()
    ApplyMinimapButtonVisibility()
end

-- ---------- Events & slash commands (fallback) ----------

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("START_LOOT_ROLL")
eventFrame:RegisterEvent("CANCEL_LOOT_ROLL")
eventFrame:RegisterEvent("CHAT_MSG_LOOT")
eventFrame:RegisterEvent("CHAT_MSG_SYSTEM")
eventFrame:RegisterEvent("CHAT_MSG_ADDON")
eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "ADDON_LOADED" then
        -- 0.30.34: try to install the level-up display hooks
        -- on EVERY addon load - the Blizzard display may only
        -- appear (load on demand) long after our own load.
        SuppressGameLevelDisplay()
        if arg1 == ADDON_NAME then
            GetDB()
            CreateOptionsPanel()
            CreateMinimapButton()
            ApplyStyle()
            Print(L.loaded)
        end
    elseif event == "PLAYER_LOGIN" then
        SuppressGameLevelDisplay()
        CreateMinimapButton()
        if ApplyMinimapButtonVisibility then
            ApplyMinimapButtonVisibility()
        end
    elseif event == "START_LOOT_ROLL" then
        if arg1 and GetLootRollItemInfo then
            local ok, _, itemName, _, quality = pcall(GetLootRollItemInfo, arg1)
            if ok and type(quality) == "number" and QUALITY_COLORS[quality] then
                pendingQuality = quality
            end
            -- Bookkeeping in pcall (0.14.4): if the record keeping
            -- ever hiccups on Forever's data, it must not take the
            -- styling down with it.
            pcall(NewRollRecord, arg1, (ok and type(itemName) == "string") and CleanItemName(itemName) or nil)
        elseif arg1 then
            pcall(NewRollRecord, arg1, nil)
        end
        -- Style immediately and again shortly after (0.14.4): the
        -- game finishes setting up its window after this event, so
        -- a single early pass was not enough.
        ApplyStyle()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.05, ApplyStyle)
            C_Timer.After(0.3, ApplyStyle)
        end
    elseif event == "PLAYER_LEVEL_UP" then
        SuppressGameLevelDisplay()
        StartLevelDisplayWatch()
        if GetDB().levelUp then
            ShowLevelUp(tonumber(arg1))
        end
    elseif event == "CANCEL_LOOT_ROLL" then
        ClearRoll(arg1)
    elseif event == "CHAT_MSG_LOOT" then
        -- 0.19.1: Forever (modern client) can deliver chat texts as
        -- "secret string" values; indexing or concatenating those
        -- from tainted addon code throws an error (reported
        -- 2026-12-20, CHAT_MSG_SYSTEM). Guard + pcall: a secret or
        -- otherwise unparsable message is skipped, never a crash.
        if not (issecretvalue and issecretvalue(arg1)) then
            pcall(LogLootDebug, "LOOT: " .. tostring(arg1))
            pcall(HandleLootMessage, arg1, "LOOT")
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        -- Forever may send the roll choices as system messages
        -- instead of loot messages (suspect since 0.14.6, acted on
        -- in 0.17.3): parse every system message too - the choice
        -- patterns are specific enough that this is safe.
        if not (issecretvalue and issecretvalue(arg1)) then
            local ok, m = pcall(tostring, arg1)
            if ok and type(m) == "string" then
                local okFind, hit = pcall(function()
                    return m:find("Bedarf") or m:find("Gier") or m:find("passt")
                        or m:find("Need") or m:find("Greed") or m:find("Pass")
                end)
                if okFind and hit then
                    pcall(LogLootDebug, "SYS: " .. m)
                end
                pcall(HandleLootMessage, m, "SYS")
            end
        end
    elseif event == "CHAT_MSG_ADDON" then
        -- 0.28.0: a group member pressed debug - his values
        -- arrive on the hidden addon channel and pop up here
        -- as a window (helpers at the top of the file). Own
        -- echoes are ignored.
        if arg1 == DBG_PREFIX and type(arg2) == "string"
            and not (issecretvalue and issecretvalue(arg2))
            and GetDB().collectDebug then
            local me = UnitName and UnitName("player")
            local sender = type(arg4) == "string" and arg4 or nil
            local senderShort = sender
                and string.match(sender, "^[^%-]+") or sender
            if senderShort ~= me then
                pcall(HandleDebugChannel, arg2, sender)
            end
        end
    end
end)

SLASH_NOIRLOOT1 = "/noirloot"
SLASH_NOIRLOOT2 = "/nlf"
SlashCmdList["NOIRLOOT"] = function(msg)
    msg = string.lower(string.gsub(msg or "", "^%s*(.-)%s*$", "%1"))
    local db = GetDB()

    if msg == "style slim" then
        db.artStyle = "slim"
        ApplyStyle()
        Print(string.format(L.styleSimple, "slim"))
    elseif msg == "style full" then
        db.artStyle = "full"
        ApplyStyle()
        Print(string.format(L.styleSimple, "full"))
    elseif msg == "options" or msg == "config" or msg == "menu" then
        CreateOptionsPanel()
        OpenOptions()
    elseif msg == "test" then
        ShowTestRoll()
    elseif msg == "" then
        local found = ApplyStyle()
        Print(string.format(L.status, string.format("%.2f", db.scale),
            db.border and L.on or L.off, db.locked and L.yes or L.no, found))
    elseif msg == "frame on" or msg == "rahmen an" then
        db.border = true
        ApplyStyle()
        Print(L.frameOn)
    elseif msg == "frame off" or msg == "rahmen aus" then
        db.border = false
        ApplyStyle()
        Print(L.frameOff)
    elseif msg == "unlock" then
        db.locked = false
        Print(L.posUnlocked)
    elseif msg == "lock" then
        db.locked = true
        local anchor = GetAnchorFrame()
        if anchor then SavePosition(anchor) end
        Print(L.posLocked)
    elseif string.sub(msg, 1, 6) == "scale " or string.sub(msg, 1, 8) == "groesse " then
        local value = tonumber(string.match(msg, "([%d%.]+)"))
        if value and value >= 0.6 and value <= 2.0 then
            db.scale = value
            ApplyStyle()
            Print(string.format(L.scaleSet, string.format("%.2f", value)))
        else
            Print(L.scaleRange)
        end
    elseif msg == "levelup on" then
        db.levelUp = true
        Print(L.levelUpOn)
    elseif msg == "levelup off" then
        db.levelUp = false
        Print(L.levelUpOff)
    elseif msg == "leveltest" then
        ShowLevelUp((UnitLevel and UnitLevel("player")) or 60)
    elseif msg == "buttons on" then
        db.ownButtons = true
        ApplyStyle()
        Print(L.ownButtonsOn)
    elseif msg == "buttons off" then
        db.ownButtons = false
        ApplyStyle()
        Print(L.ownButtonsOff)
    elseif msg == "minimap on" then
        db.showMinimapButton = true
        CreateMinimapButton()
        if ApplyMinimapButtonVisibility then
            ApplyMinimapButtonVisibility()
        end
        Print(L.minimapOn)
    elseif msg == "minimap off" then
        db.showMinimapButton = false
        if ApplyMinimapButtonVisibility then
            ApplyMinimapButtonVisibility()
        end
        Print(L.minimapOff)
    elseif msg == "debug" then
        DEBUG_OUT = true
        DEBUG_SINK = {}
        -- Debug slimmed again (0.27.3, Martin: keep the chat
        -- short - out with what is solved, in with what still
        -- decides). Parsing, units and the self-test have been
        -- proven for weeks and are gone; sizes are one line;
        -- what remains hunts the colleague's green border:
        -- settings, effective scale + the set CVar, the window
        -- size, and - new - the live anchor Y of every VISIBLE
        -- roll window, which proves whether our extra spacing
        -- really applied on that client.
        local f1 = _G.GroupLootFrame1
        -- 0.28.0: the same values once more in compact form,
        -- for the addon channel (see TrySendDebug at the top).
        local dbgEff, dbgSet, dbgUse, dbgSizes, dbgPos
        local dbgVer, dbgWin, dbgArt, dbgKids, dbgTex, dbgTim, dbgBtn
        local function n3(x)
            return tostring(math.floor((x or 0) * 1000 + 0.5) / 1000)
        end
        local function PrintWrapped(label, entries)
            local line = {}
            for i, e in ipairs(entries) do
                line[#line + 1] = e
                if #line == 4 or i == #entries then
                    Print(label .. ": " .. table.concat(line, ", "))
                    label = label .. "+"
                    line = {}
                end
            end
            if #entries == 0 then Print(label .. ": -") end
        end
        dbgVer = ADDON_VERSION
        do
            -- 0.30.34: state of the game's level-up display
            -- and of our suppression hooks on it, so the next
            -- real level-up test shows whether the hooks sit.
            local ld = _G.LevelUpDisplay
            local ex = ld and 1 or 0
            local sh = 0
            if ld and ld.IsShown then
                local okS, v = pcall(ld.IsShown, ld)
                if okS and v then sh = 1 end
            end
            Print("LvlDsp: ex=" .. ex .. " sh=" .. sh ..
                " hookShow=" .. ((ld and ld.NoirHookShow) and 1 or 0) ..
                " hookOnShow=" .. ((ld and ld.NoirHookOnShow) and 1 or 0))
        end
        Print("Debug: style=" .. tostring(db.artStyle) ..
            " ownButtons=" .. (db.ownButtons and "on" or "off") ..
            " border=" .. (db.border and "on" or "off") ..
            " scale=" .. tostring(db.scale) ..
            " ver=" .. tostring(dbgVer))
        do
            local function n3(x)
                return tostring(math.floor((x or 0) * 1000 + 0.5) / 1000)
            end
            local uiS = UIParent and UIParent.GetScale
                and UIParent:GetScale() or 0
            -- 0.27.2: the scaling SET in the game options (CVar
            -- uiScale) and whether it is on at all (useUiScale).
            local cvarSet = (GetCVar and GetCVar("uiScale")) or "?"
            local cvarUse = (GetCVar and GetCVar("useUiScale")) or "?"
            local setN = tonumber(cvarSet)
            local resW = GetScreenWidth
                and math.floor(GetScreenWidth() + 0.5) or 0
            local resH = GetScreenHeight
                and math.floor(GetScreenHeight() + 0.5) or 0
            Print("Env: uiScale=" .. n3(uiS) ..
                " set=" .. (setN and n3(setN) or tostring(cvarSet)) ..
                " use=" .. tostring(cvarUse) ..
                " res=" .. resW .. "x" .. resH)
            dbgEff = n3(uiS)
            dbgSet = setN and n3(setN) or tostring(cvarSet)
            dbgUse = tostring(cvarUse)
        end
        do
            -- One size line: all four windows were identical on
            -- every client so far; differing frames are appended.
            local first, diffs, segs = nil, {}, {}
            for i = 1, 4 do
                local gf = _G["GroupLootFrame" .. i]
                if gf and gf.NoirOrigW then
                    local ow = math.floor(gf.NoirOrigW + 0.5)
                    local oh = math.floor((gf.NoirOrigH or 0) + 0.5)
                    local nw = math.floor(gf:GetWidth() + 0.5)
                    local nh = math.floor(gf:GetHeight() + 0.5)
                    local s = "orig " .. ow .. "x" .. oh ..
                        " now " .. nw .. "x" .. nh
                    segs[#segs + 1] = ow .. "x" .. oh ..
                        ">" .. nw .. "x" .. nh
                    if not first then first = s
                    elseif s ~= first then
                        diffs[#diffs + 1] = i .. ": " .. s end
                end
            end
            if #segs > 0 then dbgSizes = table.concat(segs, "/") end
            Print("Size: " .. (first or "-") ..
                (#diffs > 0 and (" | " .. table.concat(diffs, " | "))
                    or ""))
        end
        do
            -- Live anchors of the visible roll windows (only
            -- printed while rolls are on screen). 0.30.1: plus
            -- the anchor target and the base y Blizzard laid
            -- out before our spacing shift (NoirBasePoint) -
            -- the colleague's two windows overlapped (y 50 and
            -- 106 at 97 height), and his numbers suggest his
            -- client stacks them UPWARD while our 0.27.1 shift
            -- pushes down. This shows it black on white.
            local pos, posP = {}, {}
            for i = 1, 4 do
                local gf = _G["GroupLootFrame" .. i]
                if gf and gf.IsShown and gf:IsShown()
                    and gf.GetPoint then
                    local okP, _, relTo, _, _, yOff =
                        pcall(gf.GetPoint, gf, 1)
                    if okP and yOff then
                        local yv = math.floor(yOff + 0.5)
                        local rel = "?"
                        if relTo and relTo.GetName then
                            rel = relTo:GetName() or "?"
                        elseif relTo then
                            rel = "frame"
                        end
                        rel = string.gsub(rel,
                            "^GroupLootFrame", "F")
                        local base = gf.NoirBasePoint
                            and gf.NoirBasePoint[5]
                        local bv = base
                            and math.floor(base + 0.5) or nil
                        local disp = i .. " y=" .. tostring(yv)
                        if bv and bv ~= yv then
                            disp = disp .. " b=" .. tostring(bv)
                        end
                        disp = disp .. " @" .. rel
                        pos[#pos + 1] = disp
                        posP[#posP + 1] = i .. ":" ..
                            tostring(yv) .. ":" ..
                            tostring(bv or "") .. ":" .. rel
                    end
                end
            end
            if #posP > 0 then dbgPos = table.concat(posP, ",") end
            if #pos > 0 then
                Print("Pos: " .. table.concat(pos, "  "))
            end
        end
        do
            -- 0.29.0 (Martin gave the debug room to grow again:
            -- it lands in a window on his screen and disturbs
            -- nobody). The deep look at window 1 for the green-
            -- border hunt: our own art holder + accent geometry
            -- and colour, the window's level/strata, its child
            -- frames and its texture regions - the green thing
            -- has to be one of those, and now we see them all.
            local gf = f1
            if gf then
                local lvl = gf.GetFrameLevel
                    and gf:GetFrameLevel() or "?"
                local strata = gf.GetFrameStrata
                    and gf:GetFrameStrata() or "?"
                local eff = gf.GetEffectiveScale
                    and gf:GetEffectiveScale() or 0
                Print("Win1: lvl=" .. tostring(lvl) ..
                    " strata=" .. tostring(strata) ..
                    " eff=" .. n3(eff))
                dbgWin = tostring(lvl) .. "," ..
                    tostring(strata) .. "," .. n3(eff)
                local function dim(o)
                    if o and o.GetWidth then
                        return math.floor(o:GetWidth() + 0.5),
                            math.floor(o:GetHeight() + 0.5)
                    end
                    return 0, 0
                end
                local holder = gf.NoirArtFrame
                local art = gf.NoirArt
                local acc = gf.NoirAccent
                if holder or art or acc then
                    local hw, hh = dim(holder)
                    local hlvl = holder and holder.GetFrameLevel
                        and holder:GetFrameLevel() or "?"
                    local aw, ah = dim(art)
                    local cw, ch = dim(acc)
                    local ar, ag, ab = 1, 1, 1
                    if acc and acc.GetVertexColor then
                        ar, ag, ab = acc:GetVertexColor()
                    end
                    local accCol = string.format("%.2f,%.2f,%.2f",
                        ar or 1, ag or 1, ab or 1)
                    Print("Art1: hold=" .. hw .. "x" .. hh ..
                        " lvl=" .. tostring(hlvl) ..
                        " art=" .. aw .. "x" .. ah ..
                        " acc=" .. cw .. "x" .. ch ..
                        " rgb=" .. accCol ..
                        " q=" .. tostring(gf.NoirQuality or "-"))
                    dbgArt = table.concat({
                        hw, hh, tostring(hlvl), aw, ah, cw, ch,
                        string.format("%.2f", ar or 1),
                        string.format("%.2f", ag or 1),
                        string.format("%.2f", ab or 1),
                        tostring(gf.NoirQuality or "-"),
                    }, ",")
                end
                if gf.GetChildren then
                    local okK, kids = pcall(function()
                        return { gf:GetChildren() } end)
                    if okK and kids then
                        local entries, enc = {}, {}
                        for i = 1, math.min(#kids, 8) do
                            local c = kids[i]
                            local nm = (c.GetName and c:GetName())
                                or (c.GetObjectType
                                    and c:GetObjectType()) or "?"
                            nm = string.gsub(nm,
                                "^GroupLootFrame1", "")
                            if nm == "" then nm = "?" end
                            local cw2, ch2 = dim(c)
                            local sh = (c.IsShown and c:IsShown())
                                and 1 or 0
                            entries[#entries + 1] = nm .. " " ..
                                cw2 .. "x" .. ch2 ..
                                (sh == 0 and " (off)" or "")
                            enc[#enc + 1] = nm .. ":" ..
                                cw2 .. "x" .. ch2 .. ":" .. sh
                        end
                        if gf.LootButtonContainer and
                            gf.LootButtonContainer.GetChildren then
                            local okC, ckids = pcall(function()
                                return { gf.LootButtonContainer
                                    :GetChildren() } end)
                            if okC and ckids then
                                for i = 1, math.min(#ckids, 6) do
                                    local c = ckids[i]
                                    local nm = "C-" ..
                                        ((c.GetObjectType and
                                            c:GetObjectType()) or "?")
                                    local cw3, ch3 = dim(c)
                                    local sh = (c.IsShown and
                                        c:IsShown()) and 1 or 0
                                    entries[#entries + 1] = nm ..
                                        " " .. cw3 .. "x" .. ch3 ..
                                        (sh == 0 and " (off)" or "")
                                    enc[#enc + 1] = nm .. ":" ..
                                        cw3 .. "x" .. ch3 .. ":" .. sh
                                end
                            end
                        end
                        PrintWrapped("Kids1", entries)
                        dbgKids = table.concat(enc, "~")
                    end
                end
                if gf.GetRegions then
                    local okR, regs = pcall(function()
                        return { gf:GetRegions() } end)
                    if okR and regs then
                        local entries, enc = {}, {}
                        for i = 1, #regs do
                            local r = regs[i]
                            if r and r.GetObjectType
                                and r:GetObjectType() == "Texture"
                                then
                                local path = r.GetTexture
                                    and r:GetTexture()
                                path = path and tostring(path)
                                    or "?"
                                local tail = string.match(path,
                                    "([^\\]+)$") or path
                                local tw, th = dim(r)
                                local vc = "1,1,1"
                                if r.GetVertexColor then
                                    local vr, vg, vb =
                                        r:GetVertexColor()
                                    vc = string.format(
                                        "%.2f,%.2f,%.2f",
                                        vr or 1, vg or 1, vb or 1)
                                end
                                local hid = gf.NoirHidBg
                                    and gf.NoirHidBg[r]
                                entries[#entries + 1] = tail ..
                                    " " .. tw .. "x" .. th ..
                                    " " .. vc ..
                                    (hid and " (off)" or "")
                                enc[#enc + 1] = tail .. ":" ..
                                    tw .. "x" .. th .. ":" .. vc ..
                                    ":" .. (hid and "0" or "1")
                                if #entries >= 8 then break end
                            end
                        end
                        PrintWrapped("Tex1", entries)
                        dbgTex = table.concat(enc, "~")
                    end
                end
                do
                    -- 0.30.11: timer sonde. One purpose only: why
                    -- the roll countdown bar renders nothing.
                    -- Reads window 1's Timer, changes nothing.
                    local t = gf.Timer
                    if t then
                        local tsh = (t.IsShown and t:IsShown()) and 1 or 0
                        local tal = t.GetAlpha and t:GetAlpha() or 1
                        local tlvl = t.GetFrameLevel and t:GetFrameLevel() or "?"
                        local tv, tmin, tmax = "?", "?", "?"
                        if t.GetValue then
                            local okV, v = pcall(t.GetValue, t)
                            if okV and v then tv = string.format("%.1f", v) end
                        end
                        if t.GetMinMaxValues then
                            local okM, a, b = pcall(t.GetMinMaxValues, t)
                            if okM and a then
                                tmin = string.format("%.0f", a)
                                tmax = string.format("%.0f", b or 0)
                            end
                        end
                        local bt, bsh, bal, bfile = "?", "?", 1, "?"
                        if t.GetStatusBarTexture then
                            local okT, tex = pcall(t.GetStatusBarTexture, t)
                            if okT and tex then
                                bt = "1"
                                bsh = (tex.IsShown and tex:IsShown()) and 1 or 0
                                if tex.GetAlpha then bal = tex:GetAlpha() or 1 end
                                if tex.GetTexture then
                                    local pth = tex:GetTexture()
                                    if pth then bfile = tostring(pth) end
                                end
                            else
                                bt = "0"
                            end
                        end
                        local pt = "?"
                        if t.GetPoint then
                            local okP, p1, _, _, x, y = pcall(t.GetPoint, t, 1)
                            if okP and p1 then
                                pt = tostring(p1) .. ":" ..
                                    string.format("%.0f", x or 0) .. ":" ..
                                    string.format("%.0f", y or 0)
                            end
                        end
                        Print("Tim1: sh=" .. tsh ..
                            " al=" .. string.format("%.2f", tal) ..
                            " lvl=" .. tostring(tlvl) ..
                            " val=" .. tv .. "/" .. tmin .. "/" .. tmax ..
                            " tex=" .. bt .. "/" .. tostring(bsh) ..
                            "/" .. string.format("%.2f", bal) ..
                            "/" .. bfile .. " pt=" .. pt)
                        dbgTim = table.concat({
                            tostring(tsh),
                            string.format("%.2f", tal),
                            tostring(tlvl), tv, tmin, tmax, bt,
                            tostring(bsh),
                            string.format("%.2f", bal), bfile, pt,
                        }, ",")
                    else
                        Print("Tim1: -")
                    end
                end
                do
                    -- 0.30.14: button sonde. One purpose: why the
                    -- Greed button renders nothing while Need and
                    -- Pass show. Reads window 1's three game
                    -- buttons, changes nothing.
                    local gb = FindGameButtonsDeep(gf)
                    local function binfo(b)
                        if not b then return "-" end
                        local sh = (b.IsShown and b:IsShown()) and 1 or 0
                        local al = b.GetAlpha and b:GetAlpha() or 1
                        local lv = b.GetFrameLevel and b:GetFrameLevel() or "?"
                        local bw, bh = dim(b)
                        local pt = "?"
                        if b.GetPoint then
                            local okP, p1, _, _, x, y = pcall(b.GetPoint, b, 1)
                            if okP and p1 then
                                pt = tostring(p1) .. ":" ..
                                    string.format("%.0f", x or 0) .. ":" ..
                                    string.format("%.0f", y or 0)
                            end
                        end
                        return sh .. "," ..
                            string.format("%.2f", al) .. "," ..
                            tostring(lv) .. "," .. bw .. "x" .. bh ..
                            "," .. pt
                    end
                    local bn = binfo(gb and gb.need)
                    local bg2 = binfo(gb and gb.greed)
                    local bp = binfo(gb and gb.pass)
                    Print("Btn1: n=" .. bn .. " g=" .. bg2 ..
                        " p=" .. bp)
                    dbgBtn = bn .. "~" .. bg2 .. "~" .. bp
                end
            end
        end
        local sink = DEBUG_SINK
        DEBUG_SINK = nil
        DEBUG_OUT = false
        if sink then
            -- Grouped: the values travel to the others and the
            -- window opens THERE (0.28.0). Solo - or when this
            -- client has no addon channel - it opens locally.
            local classTok = ""
            if UnitClass then
                local _, t = UnitClass("player")
                if type(t) == "string" then classTok = t end
            end
            local payload = table.concat({
                "2", tostring(db.artStyle),
                db.ownButtons and "1" or "0",
                db.border and "1" or "0",
                tostring(db.scale),
                dbgEff or "?", dbgSet or "?", dbgUse or "?",
                dbgSizes or "-", dbgPos or "-", classTok,
                tostring(dbgVer or "?"), dbgWin or "",
                dbgArt or "", dbgKids or "", dbgTex or "",
                dbgTim or "",
                dbgBtn or "",
            }, ";")
            -- 0.28.1 (Martin): HE is the developer - on his
            -- client the window always lands locally, and the
            -- others' debug lands with him too (collector
            -- option). Everyone else sends and gets no window.
            if db.collectDebug then
                ShowDebugWindow(sink)
            elseif not TrySendDebug(payload) then
                ShowDebugWindow(sink)
            end
        end
    elseif msg == "reset" then
        db.scale = defaults.scale
        db.border = defaults.border
        db.locked = defaults.locked
        db.ownButtons = defaults.ownButtons
        db.levelUp = defaults.levelUp
        db.collectDebug = defaults.collectDebug
        db.pos = nil
        ApplyStyle()
        Print(L.resetDefaults)
    else
        Print(L.commands)
    end
end
