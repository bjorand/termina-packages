-- ifconfig: shows the network interfaces, as on Linux.
--   ifconfig          every interface: wlan0 (Wi-Fi station), or ap0 when
--                     the console runs its own access point, and eth0 while
--                     a USB Ethernet adapter is plugged into the USB card
--   ifconfig -a       also the interfaces that are down
--   ifconfig wlan0    one interface only
-- Errors go to stderr with exit status 1.
-- It reads termina.wifi.status(). TERMINA 9.18.0 and later add the netmask,
-- gateway, DNS, BSSID and hostname; older firmware shows the rest.
-- eth0 comes from termina.eth.status(), TERMINA 9.19.0 and later.

local wifi = termina.wifi
local eth = termina.eth

local USAGE = "usage: ifconfig [-a] [wlan0|ap0|eth0]"
local INDENT = "        "

-- The four bytes of a dotted address, or nil.
local function octets(s)
  if not s then return nil end
  local a, b, c, d = s:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
  if not a then return nil end
  return { tonumber(a), tonumber(b), tonumber(c), tonumber(d) }
end

-- The broadcast address of ip in netmask, or nil.
local function broadcast(ip, netmask)
  local i, m = octets(ip), octets(netmask)
  if not i or not m then return nil end
  local out = {}
  for k = 1, 4 do out[k] = i[k] | (~m[k] & 255) end
  return table.concat(out, ".")
end

-- "key value" pairs of a line, the missing values left out; nil if none.
local function fields(...)
  local parts, t = {}, table.pack(...)
  for k = 1, t.n, 2 do
    local v = t[k + 1]
    if v ~= nil and v ~= "" then parts[#parts + 1] = t[k] .. " " .. tostring(v) end
  end
  if #parts == 0 then return nil end
  return table.concat(parts, "  ")
end

-- An interface: its header, then its lines (nil ones skipped).
local function show(name, flags, ...)
  print(name .. ": flags=" .. flags .. "  mtu 1500")
  local lines = table.pack(...)
  for k = 1, lines.n do
    if lines[k] then print(INDENT .. lines[k]) end
  end
  print("")
end

local function station(s)
  local mac = s.mac and s.mac:lower()
  if not s.connected then
    show("wlan0", "DOWN",
      fields("ether", mac),
      fields("saved", s.saved))
    return
  end
  show("wlan0", "UP,RUNNING",
    fields("inet", s.ip, "netmask", s.netmask, "broadcast", broadcast(s.ip, s.netmask)),
    fields("gateway", s.gateway, "dns", s.dns, "dns", s.dns2),
    fields("ether", mac),
    fields("ssid", s.ssid, "bssid", s.bssid and s.bssid:lower(), "channel", s.channel,
      "signal", s.rssi and (s.rssi .. " dBm")),
    fields("hostname", s.hostname))
end

local function accessPoint(s)
  show("ap0", "UP,RUNNING",
    fields("inet", s.ip, "netmask", s.netmask, "broadcast", broadcast(s.ip, s.netmask)),
    fields("ether", s.mac and s.mac:lower()),
    fields("ssid", s.ap, "stations", s.stations))
end

-- The wired adapter: UP while plugged in, RUNNING once the cable has a link
-- (Linux's carrier). Its address only with the DHCP lease.
local function wired(e)
  local flags = e.speed > 0 and "UP,RUNNING" or "UP"
  show("eth0", flags,
    fields("inet", e.ip, "netmask", e.netmask, "broadcast", broadcast(e.ip, e.netmask)),
    fields("gateway", e.gateway, "dns", e.dns),
    fields("ether", e.mac and e.mac:lower()),
    fields("link", e.speed > 0 and (e.speed .. " Mbit/s") or "no cable"),
    fields("RX packets", e.rx, "TX packets", e.tx, "TX dropped", e.dropped))
end

local function fail(msg)
  io.stderr:write("ifconfig: " .. msg .. "\n")
  os.exit(1)
end

local function main()
  local only, all
  for _, a in ipairs(arg) do
    if a == "-a" and not all then all = true
    elseif a:sub(1, 1) == "-" or only then io.stderr:write(USAGE .. "\n"); os.exit(1)
    else only = a end
  end
  if not wifi then fail("no termina.wifi on this firmware") end
  if only and only ~= "wlan0" and only ~= "ap0" and only ~= "eth0" then
    fail("unknown interface " .. only)
  end
  if only == "eth0" then
    local e = eth and eth.status()
    if not e then fail("eth0: no Ethernet adapter on the USB card") end
    wired(e)
    return
  end

  local s = wifi.status()
  local ap = s.mode == "ap"
  -- In access point mode the station is off: shown when asked for, or by -a.
  if only == "wlan0" or (not only and (all or not ap)) then
    if ap then
      show("wlan0", "DOWN", fields("ether", s.mac and s.mac:lower()), fields("saved", s.saved))
    else
      station(s)
    end
  end
  if only == "ap0" or (not only and ap) then
    if not ap then fail("ap0 is down (the console is a Wi-Fi station)") end
    accessPoint(s)
  end
  if not only then
    local e = eth and eth.status()
    if e then wired(e) end
  end
end

main()
