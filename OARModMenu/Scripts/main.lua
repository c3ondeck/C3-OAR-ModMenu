--[[
  C3 mod menu for One Armed Robber (UE4SS Lua mod)
  For single-player and lobbies you host with friends.

  F1 (or Insert) opens the C3 window. Hotkeys also work without it:
    F2 noclip (Space up, Ctrl down)   F3 Midas Touch   F4 speed x1 / x2 / x4
    F5 rapid fire                  F6 gold bar      F7 cash      F8 jewellery
    F9 scout (for modders): write the game's class names to scout.txt
    F10 Make It Rain   F11 Yeet the cops
    Alt+1 jewellery stand  Alt+2 battering ram  Alt+3 keycard  Alt+4 duffel bag
    Alt+5 weapon bag       Alt+6 statue mode    Alt+7 moon gravity  Alt+8 size
--]]

local UEHelpers = require("UEHelpers")
local Config = require("config")

local MOD = "[C3] "
-- This mod's folder (where C3.exe and the link files live).
local modDir = (debug.getinfo(1, "S").source:match("^@(.*[\\/])Scripts[\\/]") or "")
local recentLog = {}
local markStatusDirty
local function log(fmt, ...)
  local msg = string.format(fmt, ...)
  print(MOD .. msg .. "\n")
  table.insert(recentLog, msg)
  if #recentLog > 6 then table.remove(recentLog, 1) end
  if markStatusDirty then markStatusDirty() end
end

local MOVE_WALKING, MOVE_FALLING, MOVE_FLYING = 1, 3, 5

local state = {
  fly = false,
  noclip = false,
  speedIndex = 1,
  rapidFire = false,
}
local speedSteps = { 1, 2, 4 }
local saved = {}           -- original movement values
local savedWeapon = {}     -- [objectFullName .. "|" .. prop] = original value

-- ---------------------------------------------------------------- helpers
local function getPlayer()
  local pc = UEHelpers.GetPlayerController()
  if not pc or not pc:IsValid() then return nil end
  local pawn = pc.Pawn
  if not pawn or not pawn:IsValid() then return pc, nil end
  return pc, pawn
end

local function getMovement(pawn)
  local ok, mv = pcall(function() return pawn.CharacterMovement end)
  if ok and mv and mv:IsValid() then return mv end
  return nil
end

local function keyDown(pc, name)
  local ok, res = pcall(function() return pc:IsInputKeyDown({ KeyName = FName(name) }) end)
  return ok and res
end

local function isHost(pawn)
  local ok, res = pcall(function() return pawn:HasAuthority() end)
  return ok and res
end

local function rememberMovement(mv)
  if saved.MaxWalkSpeed then return end
  saved.MaxWalkSpeed = mv.MaxWalkSpeed
  saved.MaxFlySpeed = mv.MaxFlySpeed
  saved.BrakingDecelerationFlying = mv.BrakingDecelerationFlying
end

local function applySpeed(mv)
  rememberMovement(mv)
  local mult = speedSteps[state.speedIndex]
  mv.MaxWalkSpeed = saved.MaxWalkSpeed * mult
  mv.MaxFlySpeed = Config.FlySpeed * mult
end

-- ---------------------------------------------------------------- fly / noclip
local function setFlying(enable)
  ExecuteInGameThread(function()
    local pc, pawn = getPlayer()
    if not pawn then log("No player pawn yet. Load into a level first.") return end
    local mv = getMovement(pawn)
    if not mv then log("This pawn has no CharacterMovement component.") return end
    rememberMovement(mv)
    if enable then
      mv.MaxFlySpeed = Config.FlySpeed * speedSteps[state.speedIndex]
      mv.BrakingDecelerationFlying = 4000.0
      mv:SetMovementMode(MOVE_FLYING, 0)
    else
      mv.BrakingDecelerationFlying = saved.BrakingDecelerationFlying
      mv:SetMovementMode(MOVE_FALLING, 0)
    end
  end)
end

local function setNoclip(enable)
  ExecuteInGameThread(function()
    local _, pawn = getPlayer()
    if not pawn then return end
    pawn:SetActorEnableCollision(not enable)
  end)
end

-- Runs every frame-ish: keeps fly mode on and handles up/down.
LoopAsync(16, function()
  if not (state.fly or state.noclip) then return false end
  ExecuteInGameThread(function()
    local pc, pawn = getPlayer()
    if not pawn then return end
    local mv = getMovement(pawn)
    if not mv then return end
    if mv.MovementMode ~= MOVE_FLYING then mv:SetMovementMode(MOVE_FLYING, 0) end
    if keyDown(pc, "SpaceBar") then
      pawn:AddMovementInput({ X = 0.0, Y = 0.0, Z = 1.0 }, 1.0, true)
    elseif keyDown(pc, "LeftControl") then
      pawn:AddMovementInput({ X = 0.0, Y = 0.0, Z = -1.0 }, 1.0, true)
    end
  end)
  return false
end)

-- ---------------------------------------------------------------- rapid fire
-- Finds the gun's fire-rate settings by name (on GunBase and its parents) and
-- pushes them to the max. Config.RapidFire can pin exact {Class, Property, Value}
-- entries instead. Re-applied every second so newly picked-up guns count too.
local function lowerHas(name, words)
  local low = name:lower()
  for _, w in ipairs(words) do if low:find(w, 1, true) then return true end end
  return false
end

-- Decides the "fast" value for one property, or nil to leave it alone.
local function fastValue(name, cur)
  local tv = type(cur)
  if tv == "boolean" then
    if lowerHas(name, { "automatic", "fullauto", "full_auto" }) then return true end
    return nil
  end
  if tv ~= "number" or cur <= 0 then return nil end
  if lowerHas(name, { "rpm", "roundsperminute", "rounds_per_minute" }) then
    return cur > 30 and 3000.0 or nil
  end
  if lowerHas(name, { "delay", "cooldown", "interval", "between", "firetime", "shottime", "timeper" }) then
    return cur < 5 and 0.02 or nil
  end
  if lowerHas(name, { "firerate", "fire_rate", "rateoffire", "rate_of_fire", "shotrate" }) then
    if cur < 1 then return 0.02 elseif cur <= 60 then return 50.0 else return 3000.0 end
  end
  return nil
end

local autoProps = nil   -- list of property names found on the gun class
local function findGunProps(gun)
  local names = {}
  local cls = gun:GetClass()
  while cls and cls:IsValid() do
    local cn = cls:GetFName():ToString()
    if cn == "Actor" or cn == "Object" then break end
    pcall(function()
      cls:ForEachProperty(function(prop)
        pcall(function() table.insert(names, prop:GetFName():ToString()) end)
      end)
    end)
    cls = cls:GetSuperStruct()
  end
  return names
end

local function rapidEntries()
  if #Config.RapidFire > 0 then return Config.RapidFire end
  local guns = FindAllOf(Config.GunClass)
  if not guns or #guns == 0 then return {} end
  if not autoProps then
    autoProps = {}
    for _, pn in ipairs(findGunProps(guns[1])) do
      local ok, cur = pcall(function() return guns[1][pn] end)
      if ok and fastValue(pn, cur) ~= nil then table.insert(autoProps, pn) end
    end
    if #autoProps == 0 then
      log("Rapid fire couldn't find this game's fire-rate setting.")
    else
      log("Rapid fire found: %s", table.concat(autoProps, ", "))
    end
  end
  local list = {}
  for _, pn in ipairs(autoProps) do table.insert(list, { Class = Config.GunClass, Property = pn }) end
  return list
end

local function applyRapidFire(enable)
  ExecuteInGameThread(function()
    for _, entry in ipairs(rapidEntries()) do
      local guns = FindAllOf(entry.Class)
      for _, gun in ipairs(guns or {}) do
        pcall(function()
          local key = gun:GetFullName() .. "|" .. entry.Property
          local cur = gun[entry.Property]
          if cur == nil then return end
          if enable then
            if savedWeapon[key] == nil then savedWeapon[key] = cur end
            local v = entry.Value
            if v == nil then v = fastValue(entry.Property, savedWeapon[key]) end
            if v ~= nil then gun[entry.Property] = v end
          elseif savedWeapon[key] ~= nil then
            gun[entry.Property] = savedWeapon[key]
            savedWeapon[key] = nil
          end
        end)
      end
    end
  end)
end

LoopAsync(1000, function()
  if state.rapidFire then applyRapidFire(true) end
  return false
end)

-- ---------------------------------------------------------------- spawning
local function findClass(path)
  local cls = StaticFindObject(path)
  if cls and cls:IsValid() then return cls end
  -- Not in memory yet: load the package (path without the ".Name_C" part), then look again.
  local pkg = path:match("^(.-)%.[^/]+$") or path
  pcall(function() LoadAsset(pkg) end)
  cls = StaticFindObject(path)
  if cls and cls:IsValid() then return cls end
  return nil
end

-- Spawns one actor from a class path at a location. Game thread only.
local ZERO_ROT = { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 }
local function spawnPathAt(pawn, path, loc, quiet)
  local cls = findClass(path)
  if not cls then log("Couldn't load %s", path) return nil end
  local actor = pawn:GetWorld():SpawnActor(cls, loc, ZERO_ROT)
  if actor and actor:IsValid() then
    if not quiet then log("Spawned %s", actor:GetFName():ToString()) end
    return actor
  end
  log("Spawn failed for %s", path)
  return nil
end

local function inFront(pawn, dist, up)
  local loc = pawn:K2_GetActorLocation()
  local fwd = pawn:GetActorForwardVector()
  return { X = loc.X + fwd.X * dist, Y = loc.Y + fwd.Y * dist, Z = loc.Z + (up or 40.0) }
end

-- Runs fn(pawn) on the game thread if we're solo or the host.
local function asHost(fn)
  ExecuteInGameThread(function()
    local _, pawn = getPlayer()
    if not pawn then log("Load into a level first.") return end
    if not isHost(pawn) then
      log("You're a client in someone else's lobby. This only works solo or when you host.")
      return
    end
    fn(pawn)
  end)
end

local function spawnList(paths, label)
  if not paths or #paths == 0 then
    log("No %s items are set in config.lua.", label)
    return
  end
  asHost(function(pawn)
    local order = {}
    for i = 1, #paths do order[i] = paths[i] end
    for i = #order, 2, -1 do local j = math.random(i); order[i], order[j] = order[j], order[i] end
    for _, path in ipairs(order) do
      if findClass(path) then
        spawnPathAt(pawn, path, inFront(pawn, Config.SpawnDistance))
        return
      end
    end
    log("Couldn't load any %s item here.", label)
  end)
end

local function spawnValuable(kind) spawnList(Config.Valuables[kind], kind) end
local function spawnExtra(kind) spawnList(Config.Extras[kind], kind) end

-- ---------------------------------------------------------------- fun stuff
local playerControllerClass = nil
local function isPlayerControlled(ch)
  local ok, res = pcall(function()
    if not playerControllerClass or not playerControllerClass:IsValid() then
      playerControllerClass = StaticFindObject("/Script/Engine.PlayerController")
    end
    local c = ch.Controller
    return c and c:IsValid() and c:IsA(playerControllerClass)
  end)
  return ok and res
end

-- Every non-player character in the level (cops, guards, civilians...).
local function forEachNpc(fn)
  local chars = FindAllOf("Character")
  if not chars then return 0 end
  local n = 0
  for _, ch in ipairs(chars) do
    if ch:IsValid() and not isPlayerControlled(ch) then
      if pcall(fn, ch) then n = n + 1 end
    end
  end
  return n
end

-- Make It Rain: cash (with the odd gold bar) falls from the sky around you.
local raining = false
local function makeItRain()
  if raining then return end
  local cash = Config.Valuables.Cash or {}
  local gold = Config.Valuables.Gold or {}
  if #cash == 0 and #gold == 0 then log("No cash or gold items are set in config.lua.") return end
  raining = true
  local dropped = 0
  log("Make it rain!")
  LoopAsync(Config.RainIntervalMs, function()
    asHost(function(pawn)
      local loc = pawn:K2_GetActorLocation()
      local a = math.random() * math.pi * 2
      local r = math.random() * Config.RainRadius
      local spot = { X = loc.X + math.cos(a) * r, Y = loc.Y + math.sin(a) * r, Z = loc.Z + Config.RainHeight }
      local pool = (#gold > 0 and math.random() < 0.15) and gold or cash
      if #pool == 0 then pool = gold end
      spawnPathAt(pawn, pool[math.random(#pool)], spot, true)
    end)
    dropped = dropped + 1
    if dropped >= Config.RainCount then raining = false; return true end
    return false
  end)
end

-- Midas Touch: whatever you're looking at turns into a gold bar.
local function midasTouch()
  local gold = Config.Valuables.Gold or {}
  if #gold == 0 then log("No gold items are set in config.lua.") return end
  asHost(function(pawn)
    local pc = UEHelpers.GetPlayerController()
    local cam = pc.PlayerCameraManager
    local km = UEHelpers.GetKismetMathLibrary()
    local ks = UEHelpers.GetKismetSystemLibrary()
    local start = cam:GetCameraLocation()
    local dir = km:GetForwardVector(cam:GetCameraRotation())
    local finish = { X = start.X + dir.X * 3000, Y = start.Y + dir.Y * 3000, Z = start.Z + dir.Z * 3000 }
    local hit = {}
    local col = { R = 0, G = 0, B = 0, A = 0 }
    local wasHit = ks:LineTraceSingle(pawn, start, finish, 0, false, {}, 0, hit, true, col, col, 0.0)
    if not wasHit then log("Midas: nothing there.") return end
    local actor = UEHelpers.GetActorFromHitResult(hit)
    if not actor or not actor:IsValid() then log("Midas: that can't be turned to gold.") return end
    if actor:IsA(StaticFindObject("/Script/Engine.Pawn")) and isPlayerControlled(actor) then
      log("Midas: you can't turn players to gold.") return
    end
    -- Leave the level itself alone: skip anything bigger than a small car.
    local origin, extent = {}, {}
    actor:GetActorBounds(false, origin, extent)
    local size = math.max(extent.X or 0, extent.Y or 0, extent.Z or 0)
    if size > Config.MidasMaxSize then log("Midas: that's too big to turn to gold.") return end
    local at = actor:K2_GetActorLocation()
    local where = { X = at.X, Y = at.Y, Z = at.Z + 20.0 }
    local name = actor:GetFName():ToString()
    actor:K2_DestroyActor()
    spawnPathAt(pawn, gold[math.random(#gold)], where, true)
    log("Midas: %s is now gold.", name)
  end)
end

-- Yeet the Cops: launch every NPC into the sky.
local function yeetNpcs()
  asHost(function()
    local n = forEachNpc(function(ch)
      local a = math.random() * math.pi * 2
      local push = Config.YeetSideways
      ch:LaunchCharacter({ X = math.cos(a) * push, Y = math.sin(a) * push, Z = Config.YeetUp }, true, true)
    end)
    log("Yeeted %d NPCs.", n)
  end)
end

-- Statue Mode: freeze every NPC in place (re-applied each second for new arrivals).
state.statue = false
local function applyStatue(on)
  ExecuteInGameThread(function()
    forEachNpc(function(ch) ch.CustomTimeDilation = on and 0.0 or 1.0 end)
  end)
end
local function setStatue(on)
  state.statue = on
  asHost(function() applyStatue(on) end)
  log("Statue mode %s", on and "ON" or "off")
end
LoopAsync(1000, function()
  if state.statue then applyStatue(true) end
  return false
end)

-- Moon Gravity: floaty, high jumps.
state.moon = false
local savedGravity = {}
local function setMoon(on)
  state.moon = on
  ExecuteInGameThread(function()
    local _, pawn = getPlayer()
    local mv = pawn and getMovement(pawn)
    if not mv then return end
    if on then
      if savedGravity.g == nil then savedGravity.g = mv.GravityScale; savedGravity.j = mv.JumpZVelocity end
      mv.GravityScale = Config.MoonGravity
      mv.JumpZVelocity = savedGravity.j * Config.MoonJump
    elseif savedGravity.g ~= nil then
      mv.GravityScale = savedGravity.g
      mv.JumpZVelocity = savedGravity.j
    end
  end)
  log("Moon gravity %s", on and "ON" or "off")
end

-- Size: normal -> giant -> tiny.
local sizeSteps = { 1.0, 3.0, 0.4 }
local sizeNames = { "normal", "GIANT", "tiny" }
state.sizeIndex = 1
local function cycleSize()
  state.sizeIndex = state.sizeIndex % #sizeSteps + 1
  local s = sizeSteps[state.sizeIndex]
  ExecuteInGameThread(function()
    local _, pawn = getPlayer()
    if pawn then pawn:SetActorScale3D({ X = s, Y = s, Z = s }) end
  end)
  log("Size: %s", sizeNames[state.sizeIndex])
end

-- ---------------------------------------------------------------- scout
-- Writes every loaded class whose name looks like a weapon or valuable, plus the
-- weapon properties that look like fire rate, to scout.txt in this mod's folder.
local function scout()
  ExecuteInGameThread(function()
    local classClass = StaticFindObject("/Script/CoreUObject.Class")
    local bpClass = StaticFindObject("/Script/Engine.BlueprintGeneratedClass")
    local lines, seen = {}, {}
    local function has(name, words)
      local low = name:lower()
      for _, w in ipairs(words) do if low:find(w, 1, true) then return true end end
      return false
    end
    local function visit(obj)
      if not obj:IsValid() then return end
      local isClass = obj:IsA(classClass) or (bpClass:IsValid() and obj:IsA(bpClass))
      if not isClass then return end
      local full = obj:GetFullName()
      if full:find("/Script/Engine", 1, true) or full:find("/Script/CoreUObject", 1, true) then return end
      local name = obj:GetFName():ToString()
      if seen[full] then return end
      if has(name, Config.ScoutValuableWords) then
        seen[full] = true
        table.insert(lines, "VALUABLE  " .. full)
      elseif Config.ScoutNpcWords and has(name, Config.ScoutNpcWords) and full:find("/Game/", 1, true) then
        seen[full] = true
        table.insert(lines, "OTHER     " .. full)
      elseif has(name, Config.ScoutWeaponWords) then
        seen[full] = true
        table.insert(lines, "WEAPON    " .. full)
        pcall(function()
          obj:ForEachProperty(function(prop)
            local pn = prop:GetFName():ToString()
            if has(pn, Config.ScoutFireWords) then
              table.insert(lines, "    prop  " .. pn .. "  (" .. prop:GetClass():GetFName():ToString() .. ")")
            end
          end)
        end)
      end
    end
    ForEachUObject(function(obj) pcall(visit, obj) end)
    table.sort(lines)

    -- Deep dump: every property of a live instance of each class, with its value.
    for _, cname in ipairs(Config.ScoutDeepClasses or {}) do
      local insts = FindAllOf(cname)
      table.insert(lines, "")
      if not insts or #insts == 0 then
        table.insert(lines, "DEEP " .. cname .. ": no instance loaded")
      else
        local inst = insts[1]
        table.insert(lines, "DEEP " .. cname .. "  (" .. #insts .. " loaded)  " .. inst:GetFullName())
        local cls = inst:GetClass()
        while cls and cls:IsValid() do
          local cn = cls:GetFName():ToString()
          if cn == "Actor" or cn == "Object" then break end
          table.insert(lines, "  -- " .. cn)
          pcall(function()
            cls:ForEachProperty(function(prop)
              local pn = "?"
              pcall(function() pn = prop:GetFName():ToString() end)
              local pt = "?"
              pcall(function() pt = prop:GetClass():GetFName():ToString() end)
              local val = ""
              pcall(function()
                local v = inst[pn]
                local tv = type(v)
                if tv == "number" or tv == "boolean" or tv == "string" then val = tostring(v) end
              end)
              table.insert(lines, "    " .. pn .. "  [" .. pt .. "]  " .. val)
            end)
          end)
          pcall(function()
            cls:ForEachFunction(function(fn)
              table.insert(lines, "    fn " .. fn:GetFName():ToString())
            end)
          end)
          cls = cls:GetSuperStruct()
        end
      end
    end
    pcall(function() DumpAllObjects() end)

    local f = io.open(modDir .. "scout.txt", "w")
    if f then
      f:write(table.concat(lines, "\n"))
      f:close()
      log("Scout wrote %d lines to scout.txt in the mod folder.", #lines)
    else
      for _, l in ipairs(lines) do log("%s", l) end
    end
  end)
end

-- ---------------------------------------------------------------- actions
local function onOff(b) return b and "ON" or "off" end

local function setFly(on)
  state.fly = on
  if not on and state.noclip then state.noclip = false; setNoclip(false) end
  setFlying(state.fly)
  log("Fly %s", onOff(state.fly))
end

local function setNoclipState(on)
  state.noclip = on
  setNoclip(on)
  setFlying(on or state.fly)
  log("Noclip %s", onOff(on))
end

local function setSpeed(index)
  if not speedSteps[index] then return end
  state.speedIndex = index
  ExecuteInGameThread(function()
    local _, pawn = getPlayer()
    local mv = pawn and getMovement(pawn)
    if mv then applySpeed(mv) end
  end)
  log("Speed x%d", speedSteps[index])
end

local function setRapid(on)
  state.rapidFire = on
  applyRapidFire(on)
  log("Rapid fire %s", onOff(on))
end

-- ---------------------------------------------------------------- C3 window link
-- The C3 window (C3.exe, in this mod's folder) appends commands to c3_cmd.txt
-- and reads our state from c3_status.txt.
local cmdPath = modDir .. "c3_cmd.txt"
local statusPath = modDir .. "c3_status.txt"
local windowBeatPath = modDir .. "c3_window.txt"
local menuExe = modDir .. "C3.exe"
local toggleCount = 0
local statusDirty = true
markStatusDirty = function() statusDirty = true end

local function hostFlag()
  local _, pawn = getPlayer()
  if not pawn then return "" end
  return isHost(pawn) and "1" or "0"
end

local cachedHost = ""
local function writeStatus()
  local lines = {
    "fly=" .. (state.fly and "1" or "0"),
    "noclip=" .. (state.noclip and "1" or "0"),
    "speed=" .. state.speedIndex,
    "rapid=" .. (state.rapidFire and "1" or "0"),
    "statue=" .. (state.statue and "1" or "0"),
    "moon=" .. (state.moon and "1" or "0"),
    "size=" .. (state.sizeIndex or 1),
    "host=" .. cachedHost,
    "toggle=" .. toggleCount,
  }
  for _, l in ipairs(recentLog) do table.insert(lines, "log=" .. l:gsub("[\r\n]", " ")) end
  local f = io.open(statusPath, "w")
  if f then f:write(table.concat(lines, "\n")); f:close() end
  statusDirty = false
end

local function handleCommand(line)
  local cmd, arg = line:match("^(%S+)%s*(.-)%s*$")
  if not cmd then return end
  if cmd == "fly" then setFly(arg == "1")
  elseif cmd == "noclip" then setNoclipState(arg == "1")
  elseif cmd == "speed" then setSpeed(tonumber(arg))
  elseif cmd == "rapid" then setRapid(arg == "1")
  elseif cmd == "spawn" then spawnValuable(arg)
  elseif cmd == "extra" then spawnExtra(arg)
  elseif cmd == "rain" then makeItRain()
  elseif cmd == "midas" then midasTouch()
  elseif cmd == "yeet" then yeetNpcs()
  elseif cmd == "statue" then setStatue(arg == "1")
  elseif cmd == "moon" then setMoon(arg == "1")
  elseif cmd == "size" then cycleSize()
  end
end

local function pollCommands()
  local work = cmdPath .. ".work"
  if not os.rename(cmdPath, work) then return end
  local f = io.open(work, "r")
  if f then
    for line in f:lines() do handleCommand(line) end
    f:close()
  end
  os.remove(work)
end

local ticks = 0
LoopAsync(100, function()
  pcall(pollCommands)
  ticks = ticks + 1
  if ticks % 5 == 0 then
    ExecuteInGameThread(function()
      cachedHost = hostFlag()
      pcall(writeStatus)
    end)
  elseif statusDirty then
    pcall(writeStatus)
  end
  return false
end)

local function windowRunning()
  -- The window writes UTC .NET ticks into this file every 250 ms and deletes it on close.
  local f = io.open(windowBeatPath, "r")
  if not f then return false end
  local ticks = tonumber(f:read("*l") or "")
  f:close()
  if not ticks then return false end
  local unix = (ticks - 621355968000000000) / 10000000
  return math.abs(os.time() - unix) < 3
end

local function launchWindow()
  local f = io.open(menuExe, "rb")
  if not f then log("C3.exe not found. Run Install.bat again.") return end
  f:close()
  log("Opening the C3 window...")
  os.execute('start "" "' .. menuExe .. '"')
end

local function toggleWindow()
  if Config.AutoLaunchMenu ~= false and not windowRunning() then launchWindow() return end
  toggleCount = toggleCount + 1
  statusDirty = true
end

-- Open the window shortly after the game starts.
if Config.AutoLaunchMenu ~= false then
  ExecuteWithDelay(4000, function()
    if not windowRunning() then launchWindow() end
  end)
end

-- ---------------------------------------------------------------- hotkeys
RegisterKeyBind(Key.F1, toggleWindow)
RegisterKeyBind(Key.F2, function() setNoclipState(not state.noclip) end)
RegisterKeyBind(Key.F4, function() setSpeed(state.speedIndex % #speedSteps + 1) end)
RegisterKeyBind(Key.F5, function() setRapid(not state.rapidFire) end)
RegisterKeyBind(Key.F6, function() spawnValuable("Gold") end)
RegisterKeyBind(Key.F7, function() spawnValuable("Cash") end)
RegisterKeyBind(Key.F8, function() spawnValuable("Jewellery") end)
RegisterKeyBind(Key.F9, scout)
RegisterKeyBind(Key.F3, midasTouch)
RegisterKeyBind(Key.F10, makeItRain)
RegisterKeyBind(Key.F11, yeetNpcs)
local ALT = { ModifierKey.ALT }
RegisterKeyBind(Key.ONE, ALT, function() spawnExtra("JewelleryStand") end)
RegisterKeyBind(Key.TWO, ALT, function() spawnExtra("BatteringRam") end)
RegisterKeyBind(Key.THREE, ALT, function() spawnExtra("Keycard") end)
RegisterKeyBind(Key.FOUR, ALT, function() spawnExtra("DuffelBag") end)
RegisterKeyBind(Key.FIVE, ALT, function() spawnExtra("WeaponBag") end)
RegisterKeyBind(Key.SIX, ALT, function() setStatue(not state.statue) end)
RegisterKeyBind(Key.SEVEN, ALT, function() setMoon(not state.moon) end)
RegisterKeyBind(Key.EIGHT, ALT, cycleSize)

log("C3 loaded. F1 opens the menu.")
