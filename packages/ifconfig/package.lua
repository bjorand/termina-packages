-- ifconfig: shows the network interfaces, as on Linux.
return {
  name = "ifconfig",
  version = "1.1.0",
  description = "Shows the network interfaces (Wi-Fi, wired Ethernet): address, netmask, gateway, DNS, MAC, Wi-Fi signal",
  author = "bjorand",
  license = "MIT",
  bin = { "ifconfig" },   -- "ifconfig", or "ifconfig wlan0|ap0|eth0"
}
