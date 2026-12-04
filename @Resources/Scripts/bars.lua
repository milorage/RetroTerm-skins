-- RetroTerm helper: builds ASCII progress lines like
--   CPU      [||||||............]  33%
-- and manages the dynamic drive list (drives appear when plugged in
-- and disappear when removed).

local LETTERS = { "C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z" }
local slots = {}

-- FreeDiskSpace Type=1 values: 0 error, 1 removed, 2 unknown, 3 removable, 4 fixed, 5 network, 6 CD, 7 RAM disk
local TYPE_TAG = { [3] = "USB", [5] = "NET", [6] = "CD", [7] = "RAM" }

local function pad(s, n)
  s = tostring(s or "")
  if #s > n then return s:sub(1, n) end
  return s .. string.rep(" ", n - #s)
end

local function bar(label, pct, width)
  pct = tonumber(pct) or 0
  width = tonumber(width) or 18
  if pct < 0 then pct = 0 elseif pct > 100 then pct = 100 end
  local n = math.floor(pct / 100 * width + 0.5)
  return pad(label, 9) .. "[" .. string.rep("|", n) .. string.rep(".", width - n) .. "]"
      .. string.format("%4d%%", math.floor(pct + 0.5))
end

-- 1024-based like Rainmeter's AutoScale=1: "1.6 TB"
local function scale(bytes)
  local units = { "B", "KB", "MB", "GB", "TB", "PB" }
  local i = 1
  while bytes >= 1024 and i < #units do bytes = bytes / 1024; i = i + 1 end
  return string.format("%.1f %s", bytes, units[i])
end

local function cleanLabel(s)
  s = tostring(s or ""):upper():gsub("[%[%]#]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  return s
end

local function value(name)
  local m = SKIN:GetMeasure(name)
  return m and m:GetValue() or 0
end

local function stringValue(name)
  local m = SKIN:GetMeasure(name)
  return m and m:GetStringValue() or ""
end

function Initialize() end

function Update()
  local list = {}
  for _, L in ipairs(LETTERS) do
    local total = value("MeasureTotal_" .. L)
    if total > 0 then
      local free = value("MeasureFree_" .. L)
      local override = SKIN:GetVariable("Label" .. L, "")
      local name = override ~= "" and override or cleanLabel(stringValue("MeasureLabel_" .. L))
      if name == "" then name = "DISK" end
      list[#list + 1] = {
        letter = L,
        label = L .. ": " .. name,
        pct = 100 - free / total * 100,
        free = free, total = total,
        tag = TYPE_TAG[math.floor(value("MeasureType_" .. L))],
      }
    end
  end
  local max = tonumber(SKIN:GetVariable("MaxDrives", "10")) or 10
  slots = {}
  for i = 1, math.min(#list, max) do slots[i] = list[i] end
  return #slots
end

-- ---------- called from the skin ----------

function Line(label, measureName, width)
  return bar(label, value(measureName), width)
end

-- whole-number reading of a LibreHardwareMonitor measure, or "--" while its
-- OK variable says the sensor server isn't answering
function SensorValue(measureName, okVar)
  if SKIN:GetVariable(okVar, "0") ~= "1" then return "--" end
  return string.format("%d", math.floor(value(measureName) + 0.5))
end

function SlotLine(i, width)
  local s = slots[tonumber(i)]
  return s and bar(s.label, s.pct, width) or ""
end

function SlotDetail(i)
  local s = slots[tonumber(i)]
  if not s then return "" end
  local txt = "         " .. scale(s.free) .. " free of " .. scale(s.total)
  if s.tag then txt = txt .. "  . " .. s.tag end
  return txt
end

function SlotHidden(i)
  return slots[tonumber(i)] and 0 or 1
end

function SlotColor(i, fg, warn)
  local s = slots[tonumber(i)]
  local at = tonumber(SKIN:GetVariable("WarnAt", "90")) or 90
  return (s and s.pct >= at) and warn or fg
end

function SlotPath(i)
  local s = slots[tonumber(i)]
  return s and (s.letter .. ":\\") or ""
end

-- bottom of the last visible drive line, for the background/scanline height
function EndY()
  local first = SKIN:GetMeter("MeterSlot1")
  local detail = SKIN:GetMeter("MeterSlot1Detail")
  if not first or not detail then return 0 end
  local pitch = detail:GetY() + detail:GetH() + 4 - first:GetY()
  return first:GetY() + math.max(1, #slots) * pitch
end
