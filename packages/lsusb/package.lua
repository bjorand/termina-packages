-- lsusb: lists the USB devices plugged into the USB card.
return {
  name = "lsusb",
  version = "1.1.0",
  description = "Lists the USB devices plugged into the USB card's ports",
  author = "bjorand",
  license = "MIT",
  bin = { "lsusb" },   -- "lsusb", or "lsusb -v"
}
