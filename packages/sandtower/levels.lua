-- sandtower levels. A room is 10 cells across and 4 floors high, rows top
-- to bottom. A cell is the space above its floor slab:
--   " " no floor (a hole)       "_" floor          "#" masonry block
--   "^" spikes                  "~" loose floor    "S" start
--   "t" torch on the wall       "f" flask of life  "E" the way out
--   "1" "2" pressure plates; "a" "b" the gates they open (a by 1, b by 2)
-- links: the rooms on the left, the right and below. A room with nothing
-- below has a bottomless pit under its holes. door: the plate group that
-- opens the way out.
return {
  {
    name = "The lower halls",
    door = 1,
    rooms = {
      {
        rows = {
          "##########",
          "##########",
          "#S_t__  __",
          "#_________",
        },
        right = 2,
      },
      {
        rows = {
          "##########",
          "##  ___t__",
          "__^__  ___",
          "__________",
        },
        left = 1, right = 3,
      },
      {
        rows = {
          "##########",
          "__~~__1__ ",
          "##__ _a_E_",
          "_________#",
        },
        left = 2,
      },
    },
  },
  {
    name = "The galleries",
    door = 2,
    rooms = {
      {
        rows = {
          "##########",
          "##########",
          "#S_t_f__~_",
          "#######___",
        },
        right = 2,
      },
      {
        rows = {
          "##########",
          "## ____t_ ",
          "___  _^^__",
          "___  _____",
        },
        left = 1, right = 3,
      },
      {
        rows = {
          "##########",
          "##########",
          "_1_a___t__",
          "##########",
        },
        left = 2, right = 4,
      },
      {
        rows = {
          "##########",
          "#### ___E#",
          "__~___2 __",
          "__________",
        },
        left = 3,
      },
    },
  },
}
