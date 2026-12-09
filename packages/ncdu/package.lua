-- ncdu: disk usage browser, after the NCurses Disk Usage of Unix.
return {
  name = "ncdu",
  version = "1.0.0",
  description = "Disk usage browser: find what fills the flash or the SD card, and delete it",
  author = "bjorand",
  license = "MIT",
  bin = { "ncdu" },   -- "ncdu [-x] [dir]" at the prompt
}
