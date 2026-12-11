-- lsub: lists the USB devices plugged into the USB card, like lsusb.
return {
  name = "lsub",
  version = "1.0.0",
  description = "Lists the USB devices plugged into the USB card's ports, like lsusb",
  author = "bjorand",
  license = "MIT",
  bin = { "lsub" },   -- "lsub", or "lsub -v"
}
