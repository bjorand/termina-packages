-- ifconfig: shows the network interfaces, as on Linux.
return {
  name = "ifconfig",
  version = "1.0.1",
  description = "Shows the network interfaces: address, netmask, gateway, DNS, MAC, Wi-Fi signal",
  author = "bjorand",
  license = "MIT",
  bin = { "ifconfig" },   -- "ifconfig", or "ifconfig wlan0|ap0"
}
