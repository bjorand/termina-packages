-- lsusb: lists the USB devices plugged into the USB card.
--   lsusb      one line per device: port, vid:pid, vendor, its HID interfaces
--              or "ethernet (eth0)" for a USB Ethernet adapter
--   lsusb -v   also the card's status, each interface's report descriptor
--             size and the Ethernet adapter's status
-- It reads the files the USB card serves on /n/usb (TERMINA 9.10.0 and
-- later, with an RP2350 USB card): /n/usb/<port>/info holds "none", or
-- "vid <hex>", "pid <hex>" and one "<iface> keyboard|mouse|other" line per
-- HID interface, or "net eth0" for the Ethernet adapter (TERMINA 9.19.0 and
-- later; older cards leave the adapter out).

local ROOT = "/n/usb"
local PORTS = 4

-- A few vendors of keyboards and mice, by USB vendor ID.
local VENDORS = {
  ["03f0"] = "HP", ["0408"] = "Quanta", ["045e"] = "Microsoft",
  ["0461"] = "Primax", ["046a"] = "Cherry", ["046d"] = "Logitech",
  ["04b4"] = "Cypress", ["04ca"] = "Lite-On", ["04d9"] = "Holtek",
  ["04f2"] = "Chicony", ["054c"] = "Sony", ["057e"] = "Nintendo",
  ["05ac"] = "Apple", ["062a"] = "MosArt", ["093a"] = "Pixart",
  ["0b05"] = "ASUS", ["0c45"] = "Microdia", ["1038"] = "SteelSeries",
  ["17ef"] = "Lenovo", ["1a2c"] = "China Resource Semico",
  ["1b1c"] = "Corsair", ["1bcf"] = "Sunplus", ["1d57"] = "Xenta",
  ["1ea7"] = "Sharkoon", ["24ae"] = "Rapoo", ["258a"] = "Sino Wealth",
  ["2dc8"] = "8BitDo", ["2e8a"] = "Raspberry Pi", ["3151"] = "YICHIP",
  ["3434"] = "Keychron", ["413c"] = "Dell", ["1532"] = "Razer",
  ["046e"] = "Behavior Tech", ["0e8f"] = "GreenAsia",
  ["0b95"] = "ASIX",
}

-- The whole content of a file, or nil.
local function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("a")
  f:close()
  return s
end

-- What /n/usb/<port>/info says: nil if no device, else
-- { vid, pid, ifaces = { { n, kind }, ... } }.
local function portDevice(port)
  local text = readFile(ROOT .. "/" .. port .. "/info")
  if not text or text:match("^%s*none") then return nil end
  local dev = { ifaces = {} }
  for line in text:gmatch("[^\r\n]+") do
    local key, value = line:match("^(%S+)%s+(%S+)")
    if key == "vid" then dev.vid = value
    elseif key == "pid" then dev.pid = value
    elseif key == "net" then dev.net = value
    elseif key and key:match("^%d+$") then
      dev.ifaces[#dev.ifaces + 1] = { n = tonumber(key), kind = value }
    end
  end
  if not dev.vid then return nil end
  return dev
end

local function main()
  local verbose = false
  for _, a in ipairs(arg) do
    if a == "-v" then verbose = true
    else return print("usage: lsusb [-v]") end
  end

  local info = readFile(ROOT .. "/info")
  if not info then
    print("lsusb: no USB card (" .. ROOT .. " is not mounted; try \"mount usb\")")
    return
  end
  if verbose then
    print("USB card:")
    for line in info:gmatch("[^\r\n]+") do print("  " .. line) end
  end

  local found = 0
  for port = 1, PORTS do
    local dev = portDevice(port)
    if dev then
      found = found + 1
      local kinds = {}
      for _, i in ipairs(dev.ifaces) do kinds[#kinds + 1] = i.kind end
      if dev.net then kinds[#kinds + 1] = "ethernet (" .. dev.net .. ")" end
      local vendor = VENDORS[dev.vid:lower()]
      print(string.format("Port %d: ID %s:%s%s  %s", port, dev.vid, dev.pid,
        vendor and (" " .. vendor) or "", table.concat(kinds, ", ")))
      if verbose then
        for _, i in ipairs(dev.ifaces) do
          local desc = readFile(string.format("%s/%d/%d/desc", ROOT, port, i.n))
          print(string.format("  interface %d: %s, report descriptor %d bytes",
            i.n, i.kind, desc and #desc or 0))
        end
        if dev.net then
          local status = readFile(ROOT .. "/" .. dev.net .. "/status")
          for line in (status or ""):gmatch("[^\r\n]+") do print("  " .. line) end
        end
      end
    elseif verbose then
      print(string.format("Port %d: empty", port))
    end
  end
  if found == 0 and not verbose then print("No USB devices.") end
end

main()
