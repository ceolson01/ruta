# Smart grid golden table

This is what the smart grid does out of the box: which grid shape it picks
for 1 to 12 windows, and what the layouts look like. Review it to check the
choices feel natural. If a shape looks wrong, the fix is a change to the
scoring or the defaults, and this page and its test change with it.

`GridGoldenTableTests` pins every shape and every sketch below, and fails if
this page and the code disagree.

## Setup

- **Options:** the defaults in `GridOptions`: at most 4 columns and 3 rows,
  preferred cell aspect 1.4 (a little wider than square), empty-cell penalty
  0.35, `focusedLarger` for leftover cells, focused window first, cycling on.
- **Gaps:** the defaults in `GapOptions`, 8 pt between windows and 8 pt at
  each screen edge. The usable area is the display minus the edge gaps:
  3344×1874 on the 3360×1890 display and 1496×966 on the 1512×982 one. (A
  real visible frame also loses the menu bar, 25 to 40 pt. That changes no
  shape and no cycle order here.)

## How a shape is chosen

For *n* windows, the candidates are every *rows × columns* grid with no empty
row and no empty column, within the limits. Each gets a score, lower is
better:

```
|ln(cell aspect ÷ 1.4)| + 0.35 × empty cells
```

The cell aspect is a cell's width ÷ height after the gaps are taken out. The
logarithm makes "twice as wide as preferred" exactly as bad as "twice as
tall". Ties go to more columns on a landscape display and more rows on a
portrait one.

Past 12 windows (3 rows × 4 columns), the row limit is relaxed: 13–16
windows get 4×4, 17–20 get 5×4, and so on. No window is ever left out.

## Shapes

Shapes are *rows × columns*. The first shape is the one you get; the arrows
show what pressing the same hotkey again cycles to (the best three at most).

| Windows | 3360×1890 | 1512×982 |
|---|---|---|
| 1 | 1×1 | 1×1 |
| 2 | 1×2 → 2×1 | 1×2 → 2×1 |
| 3 | 2×2 → 1×3 → 3×1 | 2×2 → 1×3 → 3×1 |
| 4 | 2×2 → 2×3 → 1×4 | 2×2 → 2×3 → 1×4 |
| 5 | 2×3 → 3×2 → 2×4 | 2×3 → 3×2 → 2×4 |
| 6 | 2×3 → 3×2 → 2×4 | 2×3 → 3×2 → 2×4 |
| 7 | 2×4 → 3×3 | 3×3 → 2×4 |
| 8 | 2×4 → 3×3 | 3×3 → 2×4 |
| 9 | 3×3 → 3×4 | 3×3 → 3×4 |
| 10 | 3×4 | 3×4 |
| 11 | 3×4 | 3×4 |
| 12 | 3×4 | 3×4 |

### Scores

The score of each candidate, best first, to show how close the calls are.

| Windows | 3360×1890 | 1512×982 |
|---|---|---|
| 1 | 1×1 0.24 | 1×1 0.10 |
| 2 | 1×2 0.45, 2×1 0.94 | 1×2 0.60, 2×1 0.80 |
| 3 | 2×2 0.59, 1×3 0.86, 3×1 1.35 | 2×2 0.45, 1×3 1.01, 3×1 1.22 |
| 4 | 2×2 0.24, 2×3 0.86, 1×4 1.15 | 2×2 0.10, 2×3 1.01, 1×4 1.30 |
| 5 | 2×3 0.51, 3×2 1.00, 2×4 1.50 | 2×3 0.66, 3×2 0.87, 2×4 1.65 |
| 6 | 2×3 0.16, 3×2 0.65, 2×4 1.15 | 2×3 0.31, 3×2 0.52, 2×4 1.30 |
| 7 | 2×4 0.80, 3×3 0.95 | 3×3 0.81, 2×4 0.95 |
| 8 | 2×4 0.45, 3×3 0.60 | 3×3 0.46, 2×4 0.60 |
| 9 | 3×3 0.25, 3×4 1.09 | 3×3 0.11, 3×4 1.24 |
| 10 | 3×4 0.74 | 3×4 0.89 |
| 11 | 3×4 0.39 | 3×4 0.54 |
| 12 | 3×4 0.04 | 3×4 0.19 |

## Verdict on the defaults

The defaults (aspect 1.4, penalty 0.35) give natural shapes on both
displays: two windows side by side, four in 2×2, six in 2×3, never a single
row of narrow columns. No change is recommended. Four calls are worth a
look:

- **3 windows become 2×2 with the focused window down the left half**, a
  "main and stack" layout, rather than three columns. Three columns on this
  display would be 1109 pt wide and 1874 pt tall: taller than wide, which
  suits few apps. 1×3 is one press away. On a 3440×1440 ultrawide, 1×3 wins
  outright.
- **7 and 8 windows go 2×4 on the big display but 3×3 on the laptop.** The
  laptop is less wide, so four columns would be cramped there. The scores
  are close on both, and the other shape is one press away.
- **9 windows are 3×3, not 3×4.** 3×4 would leave three cells empty.
- **When the leftover cells don't fit down the first column, the focused
  window grows along the top row instead**: 4 windows in 2×3, 5 or 6 in 2×4,
  and 9 in 3×4, all shapes a repeat press cycles to. So whichever shape you
  cycle to, the focused window keeps the largest slot.

## Layouts on 3360×1890

With the default `focusedLarger`, slot 0 is the focused window's. When the
windows don't fill the grid, it takes over the leftover cells: down the first
column when they fit there, and along the first row otherwise. Either way the
focused window gets the largest slot. The other windows fill the remaining
cells left to right, then top to bottom.

Every shape a repeat press cycles to is shown, in cycle order. Sketches are
to scale, and each border line stands for an 8 pt gap.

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
