-- Configuration
local LOG_SCREEN = true -- Prints the logged data to the screen
local LOG_FILE = true -- Writes the logged data into a file
local LOG_PATH = "logs/" -- Specifies the path where the logs are stored

local RADIUS = 500 -- The radius to scan around the Player Detector
local COOLDOWN = 60 -- The cooldown between scans
local WHITELIST = { -- Players who will not be logged
    "SomeRandomPlayer",
    "SomeOtherRandomPlayer"
}

-- Helper Functions
local function printError(message)
    term.setTextColor(colors.red)
    print("[Error] " .. message)
    term.setTextColor(colors.white)
end

local function printWarning(message)
    term.setTextColor(colors.yellow)
    print("[Warn] " .. message)
    term.setTextColor(colors.white)
end

local function contains(tbl, value)
    for _, v in ipairs(tbl) do
        if value == v then
            return true
        end
    end

    return false
end

-- Peripherals
local detector = peripheral.find("playerDetector")
if not detector then
    printError("No Player Detector Peripheral Found!")
    return
end

-- Main Functions
local function printLog(name, x, y, z)
    if LOG_SCREEN then
        print(name .. " @ " .. x .. " " .. y .. " " .. z)
    end
end

local function writeLog(name, x, y, z)
    if LOG_FILE then
        local date = os.date("%Y-%m-%d")
        local path = LOG_PATH .. "playerLog-" .. date .. ".log"
        local log, err = fs.open(path, "a")
        if not log then
            error("Failed to open '" .. path .. "': " .. tostring(err))
        end

        local timestamp = os.date("%Y-%m-%d %H:%M:%S")
        log.writeLine(timestamp .. "\t" .. name .. "\t" .. x .. "\t" .. y .. "\t" .. z)
        log.close()
    end
end

local function logPlayer(name)
    local pos = detector.getPlayerPos(name)
    if not pos then
        pos = {
            x = "NaN",
            y = "NaN",
            z = "NaN"
        }
    end

    printLog(name, pos.x, pos.y, pos.z)
    writeLog(name, pos.x, pos.y, pos.z)
end

local function setup()
    term.clear()
    term.setCursorPos(1, 1)
    local timestamp = os.date("%a, %b %d %Y %H:%M:%S")
    print("Logger started on " .. timestamp .. "\nPress Ctrl+T To Exit\n")

    if not LOG_SCREEN and not LOG_FILE then
        printWarning("Both LOG_SCREEN and LOG_FILE are set to false which means that nothing will be printed or written into a file!")
    end
end

local function run()
    setup()

    while true do
        local nearby = detector.getPlayersInRange(RADIUS)

        for _, name in ipairs(nearby or {}) do
            if not contains(WHITELIST, name) then
                logPlayer(name)
            end
        end

        sleep(COOLDOWN)
    end
end

-- Start Logger
run()