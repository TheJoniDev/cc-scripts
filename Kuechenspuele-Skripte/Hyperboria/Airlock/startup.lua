-- Peripherals
local doors = peripheral.wrap("redstoneIntegrator_0")
local monitor = peripheral.wrap("back")
local modem = peripheral.wrap("right")

-- Variables
local inputs = {
    enterBtn = "down",
    exitBtn = "south",
    eExitBtn = "north"
}

local outputs = {
    outerDoor = "east",
    innerDoor = "west"
}

local DOOR_OPEN_TIME = 3
local CYCLE_TIME = 3
local CMD_CHANNEL = 12345
local ACK_CHANNEL = 12346

local lockdown = false

-- Setup
modem.open(CMD_CHANNEL)
monitor.setTextScale(1.5)

-- Functions
local function setStatus(status)
    monitor.clear()
    monitor.setCursorPos(1, 1)
    monitor.write("        AIRLOCK // ")

    if lockdown then
        monitor.write("LOCKDOWN")
    else
        if status == 0 then
            monitor.write("READY")
        elseif status == 1 then
            monitor.write("OPEN")
        elseif status == 2 then
            monitor.write("WORKING")
        end
    end
end

local function openDoor(door)
    doors.setOutput(door, true)
    setStatus(1)
    sleep(DOOR_OPEN_TIME)
    doors.setOutput(door, false)
end

local function runCycle(firstDoor, secondDoor)
    openDoor(firstDoor)
    setStatus(2)
    sleep(CYCLE_TIME)
    openDoor(secondDoor)
    setStatus(0)
end

local function setLockdown(state)
    lockdown = state
    setStatus(0)
end

local function acknowledge(packet)
    modem.transmit(ACK_CHANNEL, 0, {
        id = os.getComputerID(),
        cmd = packet,
        status = "ACK"
    })
end

-- Main Functions
local function receiveMessages()
    local message

    while true do
        _, _, _, _, message = os.pullEvent("modem_message")

        if message == "LDN" then
            setLockdown(true)
            acknowledge(message)
        elseif message == "NLD" then
            setLockdown(false)
            acknowledge(message)
        end
    end
end

local function main()
    setStatus(0)

    while true do
        if not lockdown then
            if doors.getInput(inputs.enterBtn) then
                runCycle(outputs.outerDoor, outputs.innerDoor)
            elseif doors.getInput(inputs.exitBtn) then
                runCycle(outputs.innerDoor, outputs.outerDoor)
            end
        end

        if doors.getInput(inputs.eExitBtn) then
            openDoor(outputs.innerDoor)
            setStatus(0)
        end

        sleep(0.1)
    end
end

parallel.waitForAny(receiveMessages, main)