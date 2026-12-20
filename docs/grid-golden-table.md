# Smart grid golden table

This is what the smart grid does out of the box: which grid shape it picks
for 1 to 12 windows, and what the layouts look like. Review it to check the
choices feel natural. If a shape looks wrong, the fix is a change to the
scoring or the defaults, and this page and its test change with it.

`GridGoldenTableTests` pins every shape and every sketch below, and fails if
this page and the code disagree.

## Setup

- **Displays:** a large 3360×1890, a 14" laptop's 1512×982, a 27-inch
  display turned on its side (1440×2560, portrait), and a near-square 16:18
  display (2560×2880, the shape of two 16:9 screens stacked). The last is
  slightly taller than wide, so it counts as portrait too.
- **Options:** the defaults in `GridOptions`: at most 4 columns and 3 rows
  (3 columns and 4 rows on the two portrait displays, see below),
  preferred cell aspect 1.4 (a little wider than square), empty-cell penalty
  0.35, `focusedLarger` for leftover cells, focused window first, cycling on.
- **Gaps:** the defaults in `GapOptions`: none, between windows or at the
  screen edges, so the usable area is the whole display. (A real visible
  frame also loses the menu bar, 25 to 40 pt. That changes no shape and no
  cycle order here. Neither do 8 pt gaps everywhere, the old defaults: they
  move no score by more than 0.03.)

## How a shape is chosen

For *n* windows, the candidates are every *rows × columns* grid with no empty
row and no empty column, within the limits. The limits are named for a
landscape display: at most 4 columns and 3 rows. On a portrait display they
swap, to at most 3 columns and 4 rows, so the grid follows the screen's long
side the way thirds do. A square display counts as landscape.

The orientation is the display's, from its full frame, exactly as snapping
decides it, never the shape of the usable area. So the Dock can't change it:
a 1920×1920 display with the Dock down its left side has a visible frame of
1856×1895, taller than wide, but it is still landscape, and 12 windows still
go 3×4. On the displays below the two agree anyway.

Each candidate gets a score, lower is better:

```
|ln(cell aspect ÷ 1.4)| + 0.35 × empty cells
```

The cell aspect is a cell's width ÷ height after the gaps are taken out. The
logarithm makes "twice as wide as preferred" exactly as bad as "twice as
tall". Ties go to more columns on a landscape display and more rows on a
portrait one.

Past 12 windows (3 rows × 4 columns, or 4 × 3 on a portrait display), the
row limit is relaxed. On a landscape display 13–16 windows get 4×4, 17–20
get 5×4, and so on; on a portrait one 13–15 get 5×3, 16–18 get 6×3. No
window is ever left out.

## Shapes

Shapes are *rows × columns*. The first shape is the one you get; the arrows
show what pressing the same hotkey again cycles to (the best three at most).

| Windows | 3360×1890 | 1512×982 | 1440×2560 | 2560×2880 |
|---|---|---|---|---|
| 1 | 1×1 | 1×1 | 1×1 | 1×1 |
| 2 | 1×2 → 2×1 | 1×2 → 2×1 | 2×1 → 1×2 | 2×1 → 1×2 |
| 3 | 2×2 → 1×3 → 3×1 | 2×2 → 1×3 → 3×1 | 3×1 → 2×2 → 1×3 | 3×1 → 2×2 → 1×3 |
| 4 | 2×2 → 2×3 → 1×4 | 2×2 → 2×3 → 1×4 | 4×1 → 2×2 → 2×3 | 2×2 → 4×1 → 2×3 |
| 5 | 2×3 → 3×2 → 2×4 | 2×3 → 3×2 → 2×4 | 3×2 → 2×3 | 3×2 → 2×3 |
| 6 | 2×3 → 3×2 → 2×4 | 2×3 → 3×2 → 2×4 | 3×2 → 2×3 | 3×2 → 2×3 |
| 7 | 2×4 → 3×3 | 3×3 → 2×4 | 4×2 → 3×3 | 4×2 → 3×3 |
| 8 | 2×4 → 3×3 | 3×3 → 2×4 | 4×2 → 3×3 | 4×2 → 3×3 |
| 9 | 3×3 → 3×4 | 3×3 → 3×4 | 3×3 | 3×3 |
| 10 | 3×4 | 3×4 | 4×3 | 4×3 |
| 11 | 3×4 | 3×4 | 4×3 | 4×3 |
| 12 | 3×4 | 3×4 | 4×3 | 4×3 |

### Scores

The score of each candidate, best first, to show how close the calls are.

| Windows | 3360×1890 | 1512×982 | 1440×2560 | 2560×2880 |
|---|---|---|---|---|
| 1 | 1×1 0.24 | 1×1 0.10 | 1×1 0.91 | 1×1 0.45 |
| 2 | 1×2 0.45, 2×1 0.93 | 1×2 0.60, 2×1 0.79 | 2×1 0.22, 1×2 1.60 | 2×1 0.24, 1×2 1.15 |
| 3 | 2×2 0.59, 1×3 0.86, 3×1 1.34 | 2×2 0.45, 1×3 1.00, 3×1 1.19 | 3×1 0.19, 2×2 1.26, 1×3 2.01 | 3×1 0.64, 2×2 0.80, 1×3 1.55 |
| 4 | 2×2 0.24, 2×3 0.87, 1×4 1.15 | 2×2 0.10, 2×3 1.01, 1×4 1.29 | 4×1 0.47, 2×2 0.91, 2×3 2.02 | 2×2 0.45, 4×1 0.93, 2×3 1.56 |
| 5 | 2×3 0.52, 3×2 0.99, 2×4 1.50 | 2×3 0.66, 3×2 0.85, 2×4 1.65 | 3×2 0.86, 2×3 1.67 | 3×2 0.40, 2×3 1.21 |
| 6 | 2×3 0.17, 3×2 0.64, 2×4 1.15 | 2×3 0.31, 3×2 0.50, 2×4 1.30 | 3×2 0.51, 2×3 1.32 | 3×2 0.05, 2×3 0.86 |
| 7 | 2×4 0.80, 3×3 0.94 | 3×3 0.80, 2×4 0.95 | 4×2 0.57, 3×3 1.61 | 4×2 0.59, 3×3 1.15 |
| 8 | 2×4 0.45, 3×3 0.59 | 3×3 0.45, 2×4 0.60 | 4×2 0.22, 3×3 1.26 | 4×2 0.24, 3×3 0.80 |
| 9 | 3×3 0.24, 3×4 1.10 | 3×3 0.10, 3×4 1.24 | 3×3 0.91 | 3×3 0.45 |
| 10 | 3×4 0.75 | 3×4 0.89 | 4×3 1.32 | 4×3 0.87 |
| 11 | 3×4 0.40 | 3×4 0.54 | 4×3 0.97 | 4×3 0.52 |
| 12 | 3×4 0.05 | 3×4 0.19 | 4×3 0.62 | 4×3 0.17 |

## Verdict on the defaults

The defaults (aspect 1.4, penalty 0.35) give natural shapes on the two
landscape displays: two windows side by side, four in 2×2, six in 2×3,
never a single row of narrow columns. On the portrait ones the grid stacks
instead: two windows one above the other, three in full-width rows, six in
3×2. No change is recommended. These calls are worth a look:

- **3 windows on a landscape display become 2×2 with the focused window
  down the left half**, a "main and stack" layout, rather than three
  columns. Three columns on 3360×1890 would be 1120 pt wide and 1890 pt
  tall: taller than wide, which suits few apps. 1×3 is one press away. On a
  3440×1440 ultrawide, 1×3 wins outright.
- **7 and 8 windows go 2×4 on 3360×1890 but 3×3 on the laptop.** The
  laptop is less wide, so four columns would be cramped there. The scores
  are close on both, and the other shape is one press away.
- **9 windows on a landscape display are 3×3, not 3×4.** 3×4 would leave
  three cells empty.
- **When the leftover cells don't fit down the first column, the focused
  window grows along the top row instead**: 4 windows in 2×3, 5 or 6 in 2×4,
  and 9 in 3×4, all shapes a repeat press cycles to. So whichever shape you
  cycle to, the focused window keeps the largest slot.
- **10 to 12 windows on a portrait display get 4 rows of 3**, cells about
  480×640 on 1440×2560. Before the limits swapped they got 3 rows of 4:
  slivers 360 pt wide and about 850 tall.
- **4 windows on 1440×2560 become four full-width rows** (4×1), each about
  1440×640, rather than 2×2, whose cells would be 720×1280: almost twice as
  tall as wide. 2×2 is one press away. Before the swap 4×1 wasn't allowed
  (at most 3 rows) and 2×2 won.
- **On 2560×2880, 2 windows stack as two 16:9 halves**, the way this shape
  of display is usually split, and 7 or 8 windows make 4×2 with 16:9 cells.
  Before the swap 7 and 8 got 3×3, because 4 rows weren't allowed.
- **3 windows on 2560×2880 become three full-width rows** (3×1, about
  2560×960 each). 2×2, with the focused window down the left half, is close
  behind (0.64 against 0.80) and one press away. This call doesn't depend on
  the swap: 3×1 was within the limits before.
- **9 windows on a portrait display have no second shape.** 4×3 would leave
  its last row empty, so it isn't a candidate, and 3×4 is past the swapped
  column limit.

## Layouts on 3360×1890

With the default `focusedLarger`, slot 0 is the focused window's. When the
windows don't fill the grid, it takes over the leftover cells: down the first
column when they fit there, and along the first row otherwise. Either way the
focused window gets the largest slot. The other windows fill the remaining
cells left to right, then top to bottom.

Every shape a repeat press cycles to is shown, in cycle order. Sketches are
to scale. Each border line is where neighbors meet: with the default gaps
they touch, and a gap set in Settings would sit on that line.

### 1 window

#### 1×1, first press

```
+---------------------------------------+
|                                       |
|                                       |
|                                       |
|                                       |
|                   0                   |
|                                       |
|                                       |
|                                       |
|                                       |
|                                       |
+---------------------------------------+
```

### 2 windows

#### 1×2, first press

```
+-------------------+-------------------+
|                   |                   |
|                   |                   |
|                   |                   |
|                   |                   |
|         0         |         1         |
|                   |                   |
|                   |                   |
|                   |                   |
|                   |                   |
|                   |                   |
+-------------------+-------------------+
```

#### 2×1, second press

```
+---------------------------------------+
|                                       |
|                                       |
|                   0                   |
|                                       |
|                                       |
+---------------------------------------+
|                                       |
|                   1                   |
|                                       |
|                                       |
+---------------------------------------+
```

### 3 windows

#### 2×2, first press

```
+-------------------+-------------------+
|                   |                   |
|                   |                   |
|                   |         1         |
|                   |                   |
|         0         |                   |
|                   +-------------------+
|                   |                   |
|                   |         2         |
|                   |                   |
|                   |                   |
+-------------------+-------------------+
```

#### 1×3, second press

```
+------------+-------------+------------+
|            |             |            |
|            |             |            |
|            |             |            |
|            |             |            |
|     0      |      1      |     2      |
|            |             |            |
|            |             |            |
|            |             |            |
|            |             |            |
|            |             |            |
+------------+-------------+------------+
```

#### 3×1, third press

```
+---------------------------------------+
|                                       |
|                   0                   |
|                                       |
+---------------------------------------+
|                   1                   |
|                                       |
+---------------------------------------+
|                                       |
|                   2                   |
|                                       |
+---------------------------------------+
```

### 4 windows

#### 2×2, first press

```
+-------------------+-------------------+
|                   |                   |
|                   |                   |
|         0         |         1         |
|                   |                   |
|                   |                   |
+-------------------+-------------------+
|                   |                   |
|         2         |         3         |
|                   |                   |
|                   |                   |
+-------------------+-------------------+
```

#### 2×3, second press

```
+---------------------------------------+
|                                       |
|                                       |
|                   0                   |
|                                       |
|                                       |
+------------+-------------+------------+
|            |             |            |
|     1      |      2      |     3      |
|            |             |            |
|            |             |            |
+------------+-------------+------------+
```

#### 1×4, third press

```
+---------+---------+---------+---------+
|         |         |         |         |
|         |         |         |         |
|         |         |         |         |
|         |         |         |         |
|    0    |    1    |    2    |    3    |
|         |         |         |         |
|         |         |         |         |
|         |         |         |         |
|         |         |         |         |
|         |         |         |         |
+---------+---------+---------+---------+
```

### 5 windows

#### 2×3, first press

```
+------------+-------------+------------+
|            |             |            |
|            |             |            |
|            |      1      |     2      |
|            |             |            |
|     0      |             |            |
|            +-------------+------------+
|            |             |            |
|            |      3      |     4      |
|            |             |            |
|            |             |            |
+------------+-------------+------------+
```

#### 3×2, second press

```
+-------------------+-------------------+
|                   |                   |
|                   |         1         |
|         0         |                   |
|                   +-------------------+
|                   |         2         |
|                   |                   |
+-------------------+-------------------+
|                   |                   |
|         3         |         4         |
|                   |                   |
+-------------------+-------------------+
```

#### 2×4, third press

```
+---------------------------------------+
|                                       |
|                                       |
|                   0                   |
|                                       |
|                                       |
+---------+---------+---------+---------+
|         |         |         |         |
|    1    |    2    |    3    |    4    |
|         |         |         |         |
|         |         |         |         |
+---------+---------+---------+---------+
```

### 6 windows

#### 2×3, first press

```
+------------+-------------+------------+
|            |             |            |
|            |             |            |
|     0      |      1      |     2      |
|            |             |            |
|            |             |            |
+------------+-------------+------------+
|            |             |            |
|     3      |      4      |     5      |
|            |             |            |
|            |             |            |
+------------+-------------+------------+
```

#### 3×2, second press

```
+-------------------+-------------------+
|                   |                   |
|         0         |         1         |
|                   |                   |
+-------------------+-------------------+
|         2         |         3         |
|                   |                   |
+-------------------+-------------------+
|                   |                   |
|         4         |         5         |
|                   |                   |
+-------------------+-------------------+
```

#### 2×4, third press

```
+-----------------------------+---------+
|                             |         |
|                             |         |
|              0              |    1    |
|                             |         |
|                             |         |
+---------+---------+---------+---------+
|         |         |         |         |
|    2    |    3    |    4    |    5    |
|         |         |         |         |
|         |         |         |         |
+---------+---------+---------+---------+
```

### 7 windows

#### 2×4, first press

```
+---------+---------+---------+---------+
|         |         |         |         |
|         |         |         |         |
|         |    1    |    2    |    3    |
|         |         |         |         |
|    0    |         |         |         |
|         +---------+---------+---------+
|         |         |         |         |
|         |    4    |    5    |    6    |
|         |         |         |         |
|         |         |         |         |
+---------+---------+---------+---------+
```

#### 3×3, second press

```
+------------+-------------+------------+
|            |             |            |
|            |      1      |     2      |
|            |             |            |
|            +-------------+------------+
|     0      |      3      |     4      |
|            |             |            |
|            +-------------+------------+
|            |             |            |
|            |      5      |     6      |
|            |             |            |
+------------+-------------+------------+
```

### 8 windows

#### 2×4, first press

```
+---------+---------+---------+---------+
|         |         |         |         |
|         |         |         |         |
|    0    |    1    |    2    |    3    |
|         |         |         |         |
|         |         |         |         |
+---------+---------+---------+---------+
|         |         |         |         |
|    4    |    5    |    6    |    7    |
|         |         |         |         |
|         |         |         |         |
+---------+---------+---------+---------+
```

#### 3×3, second press

```
+------------+-------------+------------+
|            |             |            |
|            |      1      |     2      |
|     0      |             |            |
|            +-------------+------------+
|            |      3      |     4      |
|            |             |            |
+------------+-------------+------------+
|            |             |            |
|     5      |      6      |     7      |
|            |             |            |
+------------+-------------+------------+
```

### 9 windows

#### 3×3, first press

```
+------------+-------------+------------+
|            |             |            |
|     0      |      1      |     2      |
|            |             |            |
+------------+-------------+------------+
|     3      |      4      |     5      |
|            |             |            |
+------------+-------------+------------+
|            |             |            |
|     6      |      7      |     8      |
|            |             |            |
+------------+-------------+------------+
```

#### 3×4, second press

```
+---------------------------------------+
|                                       |
|                   0                   |
|                                       |
+---------+---------+---------+---------+
|    1    |    2    |    3    |    4    |
|         |         |         |         |
+---------+---------+---------+---------+
|         |         |         |         |
|    5    |    6    |    7    |    8    |
|         |         |         |         |
+---------+---------+---------+---------+
```
