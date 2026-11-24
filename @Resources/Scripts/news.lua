-- RetroTerm News: merges several security RSS feeds, keeps hack/breach
-- related items, tags them, and drives a scrolling ticker.

local FEEDS = {
  { measure = 'MeasureFeed1', src = 'BLEEPINGCOMPUTER' },
  { measure = 'MeasureFeed2', src = 'HACKERNEWS' },
  { measure = 'MeasureFeed3', src = 'KREBS' },
  { measure = 'MeasureFeed4', src = 'DATABREACHES' },
  { measure = 'MeasureFeed5', src = 'THE RECORD' },
  { measure = 'MeasureFeed6', src = 'SECURITYWEEK' },
  { measure = 'MeasureFeed7', src = 'DARKREADING' },
}

-- Outage wording. Deliberately no bare "down" (takedown, shutdown) or "disrupt" (police "disrupt botnet").
local OUTAGE = { 'outage', 'downtime', '%f[%w]went down%f[%W]', '%f[%w]goes down%f[%W]', '%f[%w]go down%f[%W]', '%f[%w]is down%f[%W]',
  'knock.-offline', 'taken offline', 'went offline', 'goes offline', 'service disruption', 'disrupts service', 'disrupted service' }

-- first matching rule wins: { tag, severe, patterns... }
-- OUTAGE sits after the attribution tags (a ransomware outage stays RANSOM) but ahead of PHISH/VULN/HACK,
-- so "bug caused outage" or "rules out cyberattack in outage" reads as an outage.
local TAGS = {
  { 'RANSOM', true,  'ransom' },
  { '0-DAY',  true,  'zero%-day', '0%-day', 'zeroday' },
  { 'BREACH', true,  'breach', 'leak', 'exposed', 'stolen', 'data theft', 'records', 'customer data', 'personal data', 'extort' },
  { 'BUSTED', false, 'arrest', 'charged', 'sentenced', 'extradit', 'indict', 'pleads guilty', 'seiz', 'takedown', 'dismantl' },
  { 'APT',    false, 'apt%d', 'state%-sponsored', 'nation%-state', 'espionage', 'chinese hack', 'russian hack', 'north korea', 'iranian hack', 'lazarus', 'typhoon' },
  { 'OUTAGE', false, (unpack or table.unpack)(OUTAGE) },
  { 'PHISH',  false, 'phish', 'scam', 'fraud', 'social engineering', 'smish', 'vish' },
  { 'MALWR',  false, 'malware', 'trojan', 'botnet', 'spyware', 'backdoor', 'stealer', 'rootkit', 'worm', 'loader', 'rat ', 'wiper', 'malicious' },
  { 'VULN',   false, 'vulnerab', 'flaw', 'cve%-', 'exploit', 'patch', ' bug', 'remote code', 'known exploited' },
  { 'HACK',   false, 'hack', 'attack', 'compromis', 'intrusion', 'cyberattack', 'cyber attack', 'cybercrim', 'cyber%-attack', 'ddos', 'threat actor', 'credential', 'account takeover', 'supply chain', 'cisa' },
}

local items = {}
local ticker = ""
local offset = 0
local dirty = true

-- ---------- text helpers ----------

local UTF8 = {
  ["\226\128\152"] = "'", ["\226\128\153"] = "'", ["\226\128\156"] = '"', ["\226\128\157"] = '"',
  ["\226\128\147"] = "-", ["\226\128\148"] = "-", ["\226\128\166"] = "...", ["\194\160"] = " ",
}
local CP1252 = { ["\145"] = "'", ["\146"] = "'", ["\147"] = '"', ["\148"] = '"', ["\150"] = "-", ["\151"] = "-", ["\133"] = "...", ["\160"] = " " }
local ENT = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'", nbsp = " ", rsquo = "'", lsquo = "'", ldquo = '"', rdquo = '"', ndash = "-", mdash = "-", hellip = "..." }
local NUMENT = { [8216] = "'", [8217] = "'", [8220] = '"', [8221] = '"', [8211] = "-", [8212] = "-", [8230] = "...", [160] = " " }

local function numEntity(n)
  n = tonumber(n)
  if not n then return "" end
  if NUMENT[n] then return NUMENT[n] end
  if n >= 32 and n < 127 then return string.char(n) end
  return ""
end

local function clean(s)
  if not s then return "" end
  s = s:gsub("<!%[CDATA%[(.-)%]%]>", "%1")
  s = s:gsub("<[^>]+>", "")
  for k, v in pairs(UTF8) do s = s:gsub(k, v) end
  s = s:gsub("&#[xX](%x+);", function(h) return numEntity(tonumber(h, 16)) end)
  s = s:gsub("&#(%d+);", numEntity)
  s = s:gsub("&(%a+);", function(e) return ENT[e] or "" end)
  for k, v in pairs(CP1252) do s = s:gsub(k, v) end
  s = s:gsub("[\128-\255]", "")
  -- keep Rainmeter from treating text as variables/section refs
  s = s:gsub("%[", "("):gsub("%]", ")"):gsub("#", "")
  s = s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  return s
end

-- ---------- dates (pure arithmetic, all UTC) ----------

local MON = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }
local TZ = { GMT = 0, UTC = 0, UT = 0, Z = 0, EST = -5, EDT = -4, CST = -6, CDT = -5, MST = -7, MDT = -6, PST = -8, PDT = -7 }

local function daysFromCivil(y, m, d)
  y = (m <= 2) and (y - 1) or y
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

local function utcSeconds(y, m, d, h, mi, s)
  return daysFromCivil(y, m, d) * 86400 + h * 3600 + mi * 60 + s
end

local function parseDate(str)
  if not str then return 0 end
  local d, mon, y, h, mi, s, tz = str:match("(%d+)%s+(%a+)%s+(%d+)%s+(%d+):(%d+):?(%d*)%s*([%+%-]?%w*)")
  if not d or not MON[mon] then return 0 end
  local t = utcSeconds(tonumber(y), MON[mon], tonumber(d), tonumber(h), tonumber(mi), tonumber(s) or 0)
  local off = 0
  local sign, oh, om = tz:match("^([%+%-])(%d%d)(%d%d)$")
  if sign then
    off = (tonumber(oh) * 3600 + tonumber(om) * 60) * (sign == "-" and -1 or 1)
  elseif TZ[tz] then
    off = TZ[tz] * 3600
  end
  return t - off
end

local function nowUtc()
  local u = os.date("!*t")
  return utcSeconds(u.year, u.month, u.day, u.hour, u.min, u.sec)
end

local function age(t)
  if t == 0 then return "--" end
  local s = math.max(0, nowUtc() - t)
  if s < 3600 then return math.floor(s / 60) .. "m" end
  if s < 86400 then return math.floor(s / 3600) .. "h" end
  return math.floor(s / 86400) .. "d"
end

-- ---------- parsing ----------

local function classify(title)
  local low = title:lower() .. " "
  for _, rule in ipairs(TAGS) do
    for i = 3, #rule do
      if low:find(rule[i]) then return rule[1], rule[2] end
    end
  end
  return nil
end

local function isOutage(title)
  local low = title:lower() .. " "
  for _, p in ipairs(OUTAGE) do
    if low:find(p) then return true end
  end
  return false
end

-- ---------- outage counter ----------
-- Headlines that mention an outage, whatever their tag (a ransomware outage counts too).
-- Feeds only hold the last day or two, so the 7-day window is kept in a small file: "<time>\t<key>" per line.

local OUTAGE_DAYS = 7
local outageFile, outages = nil, nil
local outageCount = 0

local function updateOutages(all)
  if not outages then
    outages = {}
    local f = outageFile and io.open(outageFile, "r")
    if f then
      for line in f:lines() do
        local t, k = line:match("^(%d+)\t(.+)$")
        if t then outages[k] = tonumber(t) end
      end
      f:close()
    end
  end
  local cut = nowUtc() - OUTAGE_DAYS * 86400
  local changed = false
  for k, t in pairs(outages) do
    if t < cut then outages[k] = nil; changed = true end
  end
  for _, it in ipairs(all) do
    if it.outage and it.t >= cut and outages[it.key] ~= it.t then outages[it.key] = it.t; changed = true end
  end
  local n = 0
  for _ in pairs(outages) do n = n + 1 end
  outageCount = n
  if changed and outageFile then
    local f = io.open(outageFile, "w")
    if f then
      for k, t in pairs(outages) do f:write(t, "\t", k, "\n") end
      f:close()
    end
  end
end

-- ---------- search ----------

everything, tagged, query = {}, {}, ""

function applyFilter()
  if query == "" then items = tagged; return end
  local words = {}
  for w in query:lower():gmatch("%S+") do words[#words + 1] = w end
  local out = {}
  for _, it in ipairs(everything) do
    local hay = (it.title .. " " .. it.tag .. " " .. it.src):lower()
    local ok = true
    for _, w in ipairs(words) do
      if not hay:find(w, 1, true) then ok = false; break end
    end
    if ok then out[#out + 1] = it end
  end
  items = out
end

local function urlencode(s)
  return (s:gsub("[^%w%-%._~ ]", function(c) return string.format("%%%02X", c:byte()) end):gsub(" ", "+"))
end

local function rebuild()
  local all, seen = {}, {}
  for _, f in ipairs(FEEDS) do
    local m = SKIN:GetMeasure(f.measure)
    local raw = m and m:GetStringValue() or ""
    for block in raw:gmatch("<item[%s>].-</item>") do
      local title = clean(block:match("<title[^>]*>(.-)</title>"))
      local link = clean(block:match("<link[^>]*>(.-)</link>")):gsub('"', '')
      local when = parseDate(block:match("<pubDate>(.-)</pubDate>"))
      local key = title:lower():gsub("%W", ""):sub(1, 60)
      if title ~= "" and not seen[key] then
        seen[key] = true
        local tag, severe = classify(title)
        all[#all + 1] = { title = title, link = link, t = when, src = f.src,
                          tag = tag or "INFO", severe = severe, onTopic = tag ~= nil,
                          key = key, outage = isOutage(title) }
      end
    end
  end
  table.sort(all, function(a, b) return a.t > b.t end)
  updateOutages(all)
  everything = all
  tagged = {}
  for _, it in ipairs(all) do
    if it.onTopic then tagged[#tagged + 1] = it end
  end

  local parts = {}
  for i = 1, math.min(12, #tagged) do
    parts[#parts + 1] = tagged[i].tag .. ": " .. tagged[i].title:upper()
  end
  ticker = (#parts > 0) and ("  +++  " .. table.concat(parts, "  +++  ")) or "  +++  NO CARRIER - WAITING FOR FEEDS  "
  if offset > #ticker then offset = 0 end
  applyFilter()
end

-- ---------- Rainmeter hooks ----------

function Initialize()
  outageFile = SKIN:GetVariable('@') .. 'outages.txt'
  dirty = true
end

function Dirty()
  dirty = true
end

function Update()
  if dirty then dirty = false; rebuild() end
  offset = offset + (tonumber(SKIN:GetVariable('TickSpeed')) or 1)
  if offset > #ticker then offset = 0 end
  return #items
end

-- ---------- functions called from the skin ----------

function Ticker(width)
  width = tonumber(width) or 60
  if ticker == "" then return "" end
  local loop = ticker
  while #loop < width * 2 do loop = loop .. ticker end
  loop = loop .. loop
  local o = math.floor(offset)
  return loop:sub(o + 1, o + width)
end

function Meta(i)
  local it = items[tonumber(i)]
  if not it then return "" end
  local tag = it.tag .. string.rep(" ", 7 - #it.tag)
  local a = age(it.t)
  return tag .. string.rep(" ", 4 - #a) .. a .. "  " .. it.src
end

function Title(i)
  i = tonumber(i)
  local it = items[i]
  if it then return it.title end
  if i ~= 1 then return "" end
  if query ~= "" then return "No matches in recent feeds. Click WEB to search the wider news." end
  return "Waiting for feeds..."
end

-- called by the InputText plugin
function Search(q)
  q = tostring(q or ""):gsub("[%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  q = q:gsub("[%[%]#]", "")
  query = q
  applyFilter()
end

function SearchVar()
  Search(SKIN:GetVariable('SearchQ') or '')
end

function Query()
  return query
end

function QueryText()
  if query == "" then return "type to search recent events..." end
  return query
end

function QueryColor(fg, dim)
  return query == "" and dim or fg
end

function WebURL()
  local q = query ~= "" and query or "data breach"
  return "https://duckduckgo.com/?q=" .. urlencode(q .. " hack OR breach OR cyberattack") .. "&iar=news&ia=news"
end

function Link(i)
  local it = items[tonumber(i)]
  return (it and it.link ~= "") and it.link or "about:blank"
end

function Color(i, fg, warn)
  local it = items[tonumber(i)]
  return (it and it.severe) and warn or fg
end

function Count()
  if query ~= "" then
    return #items .. " HITS FOR '" .. query:upper():sub(1, 18) .. "' IN " .. #everything .. " ITEMS"
  end
  -- MeterFooter colors "OUTAGES 7D: n" with #Warn# from 3 on (InlinePattern2 in News.ini)
  return #items .. " ITEMS  .  7 FEEDS  .  OUTAGES " .. OUTAGE_DAYS .. "D: " .. outageCount
end
