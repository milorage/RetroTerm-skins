-- RetroTerm weather: parses Open-Meteo JSON from the WebParser measure
-- and serves values/icon names to the skin via inline Lua.
-- Icons live in @Resources\Images\wx\<kind>.png and <kind>-sm.png

local lastRaw = nil
local W = { ok = false }

local function kind(code, isDay)
  code = tonumber(code) or -1
  if code == 0 or code == 1 then return isDay and "sun" or "moon", (code == 0 and "CLEAR" or "MOSTLY CLEAR") end
  if code == 2 then return isDay and "partly" or "partlynight", "PARTLY CLOUDY" end
  if code == 3 then return "cloud", "OVERCAST" end
  if code == 45 or code == 48 then return "fog", "FOG" end
  if code >= 51 and code <= 57 then return "drizzle", "DRIZZLE" end
  if code == 66 or code == 67 then return "rain", "FREEZING RAIN" end
  if code >= 61 and code <= 65 then return "rain", "RAIN" end
  if code >= 80 and code <= 82 then return "rain", "SHOWERS" end
  if (code >= 71 and code <= 77) or code == 85 or code == 86 then return "snow", "SNOW" end
  if code >= 95 then return "storm", "T-STORMS" end
  return "none", "UNKNOWN"
end

local function num(block, key)
  return tonumber(block:match('"' .. key .. '":(%-?[%d%.]+)'))
end

local function arr(block, key)
  local t = {}
  local s = block:match('"' .. key .. '":%[(.-)%]')
  if s then
    for v in s:gmatch('[^,]+') do t[#t + 1] = (v:gsub('"', '')) end
  end
  return t
end

local function dow(date)
  local y, m, d = date:match('(%d+)-(%d+)-(%d+)')
  if not y then return "---" end
  return os.date('%a', os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }):upper()
end

local function round(x) return x and math.floor(x + 0.5) or nil end

local function parse(raw)
  local cur = raw:match('"current":(%b{})')
  local daily = raw:match('"daily":(%b{})')
  if not cur or not daily then W = { ok = false }; return end
  local isDay = num(cur, 'is_day') == 1
  local k, label = kind(num(cur, 'weather_code'), isDay)
  W = {
    ok = true,
    temp = round(num(cur, 'temperature_2m')),
    feels = round(num(cur, 'apparent_temperature')),
    hum = round(num(cur, 'relative_humidity_2m')),
    wind = round(num(cur, 'wind_speed_10m')),
    kind = k, label = label,
    time = (cur:match('"time":"[^"]*T(%d%d:%d%d)"') or "--:--"),
    days = {},
  }
  local dates, codes, hi, lo = arr(daily, 'time'), arr(daily, 'weather_code'),
      arr(daily, 'temperature_2m_max'), arr(daily, 'temperature_2m_min')
  for i = 1, #dates do
    local dk, dl = kind(codes[i], true)
    W.days[i] = { name = (i == 1) and "TODAY" or dow(dates[i]), kind = dk, label = dl,
                  hi = round(tonumber(hi[i])), lo = round(tonumber(lo[i])) }
  end
end

function Initialize()
  mRaw = SKIN:GetMeasure('MeasureWxRaw')
end

function Update()
  local raw = mRaw and mRaw:GetStringValue() or ""
  if raw ~= lastRaw then
    lastRaw = raw
    if raw ~= "" then parse(raw) end
  end
  return W.ok and 1 or 0
end

-- ---------- functions called from the skin ----------

function Icon()
  return W.ok and W.kind or "none"
end

function Get(key)
  if not W.ok then
    if key == 'label' then return "NO CARRIER" end
    return "--"
  end
  local v = W[key]
  return v == nil and "--" or tostring(v)
end

local function day(i) return W.ok and W.days[tonumber(i)] or nil end

function DayName(i)  local d = day(i); return d and d.name or "---" end
function DayIcon(i)  local d = day(i); return (d and d.kind or "none") .. "-sm" end
function DayLabel(i) local d = day(i); return d and d.label or "NO DATA" end
function DayHL(i)
  local d = day(i)
  if not d then return "-- / --" end
  return tostring(d.hi or "--") .. " / " .. tostring(d.lo or "--")
end
