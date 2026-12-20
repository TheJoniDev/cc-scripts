-- Variables
local w, h = term.getSize()
local splitX = math.floor(w / 2)
local consoleWin, protocolWin
local oldTerm = term.current()

local VERSION = "v0.1.0"

local MAX_CHANNELS = 128
local MIN_CHANNEL = 0
local MAX_CHANNEL = 65535
local BROADCAST_CHANNEL = 65535

local modems = {}
local selected = {}


-- Setup UI
local function drawThinVLine(x, y1, y2, color)
    term.setTextColor(color)

    for y = y1, y2 do
        term.setCursorPos(x, y)
        term.write(("\149"))
    end

    term.setTextColor(colors.white)
end

local function drawThinHLine(y, x1, x2, color)
    term.setTextColor(color)

    term.setCursorPos(x1, y)
    term.write(("\140"):rep(x2 - x1 + 1))

    term.setTextColor(colors.white)
end

local function drawUI()
    term.clear()
    term.setCursorPos(1, 1)
    term.setBackgroundColor(colors.gray)
    term.clearLine()
    term.setCursorPos(splitX - 6, 1)
    term.write("BadNet " .. VERSION)

    term.setCursorPos(1, 2)
    term.setBackgroundColor(colors.black)
    term.setTextColor(colors.gray)
    term.write(("\140"):rep(w))

    drawThinVLine(splitX, 3, h, colors.lightGray)
    drawThinHLine(3, 1, w, colors.lightGray)

    consoleWin = window.create(term.native(), 1, 4, splitX - 2, h - 3)
    protocolWin = window.create(term.native(), splitX + 2, 4, w - splitX - 2, h - 3)

    term.setCursorPos(2, 3)
    term.write(" Console ")
    term.setCursorPos(splitX + 2, 3)
    term.write(" Listener ")

    term.redirect(consoleWin)
end


-- Text Helpers
local function printColored(message, color)
    term.setTextColor(color)
    write(message)
    term.setTextColor(colors.white)
    print()
end

local function printNL(lines)
    lines = lines or 1
    write(("\n"):rep(lines))
end

local function printWithNL(message)
    print(message .. "\n")
end

local function nextPage()
    read()
    term.clear()
    term.setCursorPos(1, 1)
end

local function printError(message)
    printColored("[Error] " .. message, colors.red)
end

local function printWarning(message)
    printColored("[Warn] " .. message, colors.yellow)
end

local function printSuccess(message)
    printColored(message, colors.green)
end

local function printUsage(usage)
    printColored("Usage: " .. usage, colors.red)
end

local function printLog(message, color)
    term.redirect(protocolWin)
    printColored(message, color)
    term.redirect(consoleWin)
    consoleWin.restoreCursor()
end

local function listItems(tbl)
    return table.concat(tbl, ", ")
end

local function splitArgs(raw)
    local args = {}

    for token in raw:gmatch("%S+") do
        table.insert(args, token)
    end

    return args
end

-- Table Helpers
local function contains(tbl, value)
    for _, v in ipairs(tbl) do
        if v == value then
            return true
        end
    end

    return false
end

local function removeValue(tbl, value)
    for i = #tbl, 1, -1 do
        if tbl[i] == value then
            table.remove(tbl, i)
        end
    end
end

local function deduplicateTable(tbl)
    local deduplicated = {}

    for _, v in ipairs(tbl) do
        if not contains(deduplicated, v) then
            table.insert(deduplicated, v)
        end
    end

    return deduplicated
end

-- Modem Helpers
local function getModemEntry(name)
    for _, entry in ipairs(modems) do
        if entry.name == name then
            return entry
        end
    end

    return nil
end

local function getModemIndex(name)
    for i, entry in ipairs(modems) do
        if entry.name == name then
            return i
        end
    end

    return nil
end

local function getSortedModems()
    local sorted = {}

    for _, modem in ipairs(modems) do
        table.insert(sorted, modem.name)
    end

    for _, name in ipairs(peripheral.getNames()) do
        if peripheral.getType(name) == "modem" then
            table.insert(sorted, name)
        end
    end

    return deduplicateTable(sorted)
end

local function getModemName(arg)
    local sortedModems = getSortedModems()
    local id = tonumber(arg)

    if id and id % 1 == 0 then
        return sortedModems[id]
    end

    if contains(sortedModems, arg) then
        return arg
    end

    return nil
end

local function validateChannel(channel)
    return type(channel) == "number"
        and channel % 1 == 0
        and channel >= MIN_CHANNEL
        and channel <= MAX_CHANNEL
end

local function parseChannels(args)
    local candidates = {}
    local failed = {}

    for _, arg in ipairs(args) do
        local startStr, endStr = arg:match("^(%d+)%-(%d+)$")

        if startStr and endStr then
            -- Handle channel ranges
            local startCh = tonumber(startStr)
            local endCh = tonumber(endStr)

            if startCh <= endCh and validateChannel(startCh) and validateChannel(endCh) then
                if endCh - startCh > MAX_CHANNELS then
                    printWarning("Channels exceed capacity limit: " .. arg)
                    return
                end

                for ch = startCh, endCh do
                    table.insert(candidates, ch)
                end
            else
                table.insert(failed, arg)
            end
        else
            -- Handle single channels
            local ch = tonumber(arg)

            if ch then
                table.insert(candidates, ch)
            else
                table.insert(failed, arg)
            end
        end
    end

    -- Filter invalid channels
    local valid = {}
    for _, ch in ipairs(candidates) do
        if validateChannel(ch) then
            table.insert(valid, ch)
        else
            table.insert(failed, ch)
        end
    end

    return deduplicateTable(valid), deduplicateTable(failed)
end

local function parsePayload(raw)
    local s = raw:match("^%s*(.-)%s*$")
    if s == "" then
        return false, nil
    end

    if s == "nil" then
        return true, nil
    end

    local value = textutils.unserialize(s)
    if value ~= nil then
        return true, value
    end

    return false, nil
end


-- Main Functions
local function showHelp(args)
    if #args > 0 then
        printUsage("help")
        return
    end

    term.clear()
    term.setCursorPos(1, 1)
    printWithNL("Info")
    printWithNL("1) Rednet uses the same channel IDs as computer IDs (Example: A message sent from computer 1 to computer 3 sends on channel 3 with replyChannel 1)")
    printWithNL("2) The Rednet broadcast channel is " .. BROADCAST_CHANNEL)
    printNL(2)
    write("[Page 1/5]")
    nextPage()
    printWithNL("3) All channel arguments accept ranges like 1-3 or 430-450")
    printWithNL("4) Each modem can only have a max of 128 channels open at once")
    printNL(7)
    write("[Page 2/5]")
    nextPage()
    printWithNL("Available Commands:")
    printWithNL("help - Show this help")
    printWithNL("exit - Exit BadNet")
    printWithNL("clear [right] - Clear console/listener")
    printWithNL("init <modem(s)|'all'> - Initialize modem(s)")
    printWithNL("uninit <modem(s)|'all'> - Uninitialize modem(s)")
    write("[Page 3/5]")
    nextPage()
    printWithNL("list - List modems")
    printWithNL("select <modem(s)|id(s)|'all'|'none'> - Select modem(s) for operations")
    printWithNL("listen <channel(s)> - Listen on channel(s)")
    printWithNL("unlisten <channel(s)|'all'> - Stop listening on channel(s)")
    printNL()
    write("[Page 4/5]")
    nextPage()
    printWithNL("send <channel> <replyCh> <payload> - Send a payload as a Lua literal")
    printNL(10)
    write("[Page 5/5]")
    nextPage()
end

local function exitProgram()
    for _, entry in ipairs(modems) do
        peripheral.wrap(entry.name).closeAll()
    end

    term.redirect(oldTerm)
    term.clear()
    term.setCursorPos(1, 1)

    printColored("Exited BadNet", colors.red)
end

local function clearOutput(args)
    if #args == 0 then
        term.clear()
        term.setCursorPos(1, 1)
    elseif #args == 1 and args[1] == "right" then
        protocolWin.clear()
        protocolWin.setCursorPos(1, 1)
        consoleWin.restoreCursor()
    else
        printUsage("clear [right]")
    end
end

local function listModems(args)
    if #args > 0 then
        printUsage("list")
        return
    end

    local sortedModems = getSortedModems()

    if #sortedModems == 0 then
        printWarning("No modems found")
        return
    end

    print("ID   Active Side      S")

    for i, name in ipairs(sortedModems) do
        local isInit = getModemEntry(name) ~= nil
        local isSelected = contains(selected, name)

        term.write(("%-5d"):format(i))
        term.setTextColor(isInit and colors.lime or colors.red)
        term.write(("%-6s "):format(isInit and "True" or "False"))
        term.setTextColor(colors.white)
        term.write(("%-9s "):format(name))
        print((isSelected and "X" or " "))
    end
end

local function initModems(args)
    if #args == 0 then
        printUsage("init <modem(s)|'all'>")
        return
    end

    local sortedModems = getSortedModems()
    local initialized = {}

    if #sortedModems == 0 then
        printWarning("No modems found")
        return
    end

    -- Handle 'all'
    if #args == 1 and args[1] == "all" then
        for _, name in ipairs(sortedModems) do
            if not getModemEntry(name) then
                table.insert(modems, { name = name, channels = {}})
                table.insert(initialized, name)
            end
        end

        if #initialized > 0 then
            printSuccess("Successfully initialized: " .. listItems(initialized))
        else
            printWarning("No uninitialized modems found")
        end

        return
    end

    local skipped = {}
    local failed = {}

    -- Handle normal names
    for _, arg in ipairs(deduplicateTable(args)) do
        local name = getModemName(arg)

        if name then
            if not getModemEntry(name) then
                table.insert(modems, { name = name, channels = {} })
                table.insert(initialized, name)
            else
                table.insert(skipped, name)
            end
        else
            table.insert(failed, arg)
        end
    end

    if #initialized > 0 then
        printSuccess("Successfully initialized: " .. listItems(initialized))
    end

    if #skipped > 0 then
        printWarning("Already initialized: " .. listItems(skipped))
    end

    if #failed > 0 then
        printError("Not found: " .. listItems(failed))
    end
end

local function uninitModems(args)
    if #args == 0 then
        printUsage("uninit <modem(s)|'all'>")
        return
    end

    if #modems == 0 then
        printWarning("No modems initialized")
        return
    end

    local removed = {}

    -- Handle 'all'
    if #args == 1 and args[1] == "all" then
        for i = #modems, 1, -1 do
            local name = modems[i].name
            peripheral.wrap(name).closeAll()
            removeValue(selected, name)
            table.remove(modems, i)
            table.insert(removed, name)
        end

        printSuccess("Uninitialized modems: " .. listItems(removed))
        return
    end

    local skipped = {}
    local failed = {}

    -- Handle normal names
    for _, arg in ipairs(deduplicateTable(args)) do
        local name = getModemName(arg)

        if name then
            if getModemEntry(name) then
                peripheral.wrap(name).closeAll()
                table.remove(modems, getModemIndex(name))
                removeValue(selected, name)
                table.insert(removed, name)
            else
                table.insert(skipped, name)
            end
        else
            table.insert(failed, arg)
        end
    end

    if #removed > 0 then
        printSuccess("Uninitialized modems: " .. listItems(removed))
    end

    if #skipped > 0 then
        printWarning("Not initialized: " .. listItems(skipped))
    end

    if #failed > 0 then
        printError("Not found: " .. listItems(failed))
    end
end

local function selectModems(args)
    if #args == 0 then
        printUsage("select <modem(s)|'all'|'none'>")
        return
    end

    if #modems == 0 then
        printWarning("No modems initialized")
        return
    end

    -- Handle 'all' and 'none'
    if #args == 1 and args[1] == "all" then
        selected = {}

        for _, entry in ipairs(modems) do
            table.insert(selected, entry.name)
        end

        printSuccess("Successfully selected: " .. listItems(selected))
        return
    elseif #args == 1 and args[1] == "none" then
        if #selected > 0 then
            selected = {}
            printSuccess("Deselected all modems")
        else
            printWarning("No modems to deselect")
        end

        return
    end

    local toSelect = {}
    local notInit = {}
    local failed = {}

    -- Handle normal names
    for _, arg in ipairs(deduplicateTable(args)) do
        local name = getModemName(arg)

        if name then
            if getModemEntry(name) then
                table.insert(toSelect, name)
            else
                table.insert(notInit, name)
            end
        else
            table.insert(failed, arg)
        end
    end

    if #toSelect > 0 then
        selected = toSelect
        printSuccess("Successfully selected: " .. listItems(selected))
    end

    if #notInit > 0 then
        printWarning("Not initialized: " .. listItems(notInit))
    end

    if #failed > 0 then
        printError("Not found: " .. listItems(failed))
    end
end

local function listen(args)
    if #args == 0 then
        printUsage("listen <channel(s)>")
        return
    end

    if #selected == 0 then
        printError("No modems selected")
        return
    end

    local candidates, failed = parseChannels(args)
    local opened = {}
    local noCapacity = {}
    local unchanged = {}

    if #candidates == 0 then
        printError("Invalid channels: " .. listItems(failed))
        return
    end

    for _, name in ipairs(selected) do
        local entry = getModemEntry(name)
        local modem = peripheral.wrap(name)
        local final_candidates = {}

        -- Filter already opened channels
        for _, ch in ipairs(candidates) do
            if not contains(entry.channels, ch) then
                table.insert(final_candidates, ch)
            end
        end

        -- Check channel capacity
        if #final_candidates > 0 then
            if (#entry.channels + #final_candidates) <= MAX_CHANNELS then
                for _, ch in ipairs(final_candidates) do
                    modem.open(ch)
                    table.insert(entry.channels, ch)
                end
                table.insert(opened, name)
            else
                local free = MAX_CHANNELS - #entry.channels
                table.insert(noCapacity, ("%s (%d free)"):format(name, free))
            end
        else
            table.insert(unchanged, name)
        end
    end

    if #opened > 0 then
        printSuccess("Opened channels on: " .. listItems(opened))
    else
        printWarning("No new channels opened")
    end

    if #noCapacity > 0 then
        printWarning("Not enough capacity on: " .. listItems(noCapacity))
    end

    if #unchanged > 0 then
        printWarning("Channels already open on: " .. listItems(unchanged))
    end

    if #failed > 0 then
        printWarning("Invalid channels: " .. listItems(failed))
    end
end

local function unlisten(args)
    if #args == 0 then
        printUsage("unlisten <channel(s)|'all'>")
        return
    end

    if #selected == 0 then
        printError("No modems selected")
        return
    end

    local successful = {}
    local unchanged = {}

    -- Handle 'all'
    if #args == 1 and args[1] == "all" then
        for _, name in ipairs(selected) do
            local entry = getModemEntry(name)
            local modem = peripheral.wrap(name)

            if #entry.channels > 0 then
                modem.closeAll()
                entry.channels = {}
                table.insert(successful, name)
            else
                table.insert(unchanged, name)
            end
        end

        if #successful > 0 then
            printSuccess("Closed channels on: " .. listItems(successful))
        else
            printWarning("No channels to close")
        end

        if #unchanged > 0 then
            printWarning("No channels open on: " .. listItems(unchanged))
        end

        return
    end

    local candidates, failed = parseChannels(args)

    if #candidates == 0 then
        printError("Invalid channels: " .. listItems(failed))
        return
    end

    -- Handle normal names
    for _, name in ipairs(selected) do
        local entry = getModemEntry(name)
        local modem = peripheral.wrap(name)
        local modified = false

        for _, ch in ipairs(candidates) do
            if contains(entry.channels, ch) then
                modem.close(ch)
                removeValue(entry.channels, ch)
                modified = true
            end
        end

        if modified then
            table.insert(successful, name)
        else
            table.insert(unchanged, name)
        end
    end

    if #successful > 0 then
        printSuccess("Closed channels on: " .. listItems(successful))
    else
        printWarning("No channels closed")
    end

    if #unchanged > 0 then
        printWarning("All channels already closed on: " .. listItems(unchanged))
    end

    if #failed > 0 then
        printWarning("Invalid channels: " .. listItems(failed))
    end
end

local function sendPayload(raw)
    local args = splitArgs(raw)

    if #args < 3 then
        printUsage("send <channel> <replyChannel> <payload>")
        return
    end

    if #selected == 0 then
        printError("No modems selected")
        return
    end

    local ch = tonumber(args[1])
    local replyCh = tonumber(args[2])

    if not validateChannel(ch) then
        printError("Invalid channel: " .. args[1])
        return
    end

    if not validateChannel(replyCh) then
        printError("Invalid replyChannel: " .. args[2])
        return
    end

    local rawPayload = raw:match("^%s*%S+%s+%S+%s*(.+)$")
    local valid, payload = parsePayload(rawPayload)
    if not valid then
        printError("Malformed payload: " .. rawPayload)
        return
    end

    for _, name in ipairs(selected) do
        local modem = peripheral.wrap(name)
        modem.transmit(ch, replyCh, payload)
    end

    printSuccess("Message sent on: " .. listItems(selected))
end

local function dropModem(name)
    local i = getModemIndex(name)
    removeValue(selected, name)
    table.remove(modems, i)
    printLog("Modem detached: " .. name, colors.red)
end


-- Main Loops
local function commandLoop()
    while true do
        term.setTextColor(colors.red)
        term.write("BadNet > ")
        term.setTextColor(colors.white)

        local input = read():match("^%s*(.-)%s*$")

        if input ~= "" then
            local cmd, rest = input:match("(%S+)%s*(.*)$")
            cmd = cmd:lower()

            if cmd == "send" then
                sendPayload(rest)
            else
                local args = splitArgs(rest)

                if cmd == "help" then
                    showHelp(args)
                elseif cmd == "exit" then
                    exitProgram()
                    return
                elseif cmd == "clear" then
                    clearOutput(args)
                elseif cmd == "init" then
                    initModems(args)
                elseif cmd == "uninit" then
                    uninitModems(args)
                elseif cmd == "list" then
                    listModems(args)
                elseif cmd == "select" then
                    selectModems(args)
                elseif cmd == "listen" then
                    listen(args)
                elseif cmd == "unlisten" then
                    unlisten(args)
                else
                    printError("Unknown command: " .. cmd)
                end
            end
        else
            printColored("Please enter a valid command", colors.red)
        end
    end
end

local function listenerLoop()
    local hasLog = false

    protocolWin.setTextColor(colors.orange)
    protocolWin.write("Waiting for traffic...")
    consoleWin.restoreCursor()

    while true do
        local event = { os.pullEvent() }
        local eventName = event[1]

        if eventName == "modem_message" then
            local _, side, channel, replyChannel, message = table.unpack(event)
            local payload = type(message) == "table"
                and textutils.serialize(message, { compact = true })
                or tostring(message)

            if not hasLog then
                hasLog = true
                protocolWin.clear()
                protocolWin.setCursorPos(1, 1)
            end

            printLog(string.format("[%s | %d->%d] %s", side, replyChannel, channel, payload), colors.yellow)
        elseif eventName == "peripheral_detach" then
            local name = event[2]
            if getModemEntry(name) then
                dropModem(name)
            end
        end
    end
end

-- Run
drawUI()
parallel.waitForAny(commandLoop, listenerLoop)