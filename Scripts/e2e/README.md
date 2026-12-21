# End-to-end tests

Checks that Ruta really tiles a real desktop, not just that its planner does the
right sums.

```sh
make e2e
```

It briefly takes focus and moves a few windows around. Leave the keyboard and
mouse alone for the few seconds it runs.

## What it does

1. Starts a small host app that opens six plain windows ("E2E 1" to "E2E 6").
   They're the only windows touched: it never moves yours. Later it starts a
   second copy of the host, under another bundle ID, with three more ("E2E B 1"
   to "E2E B 3").
2. Asks Ruta Dev, through its `ruta-dev://` URLs, to run commands, and reads
   back what Ruta saw from the [debug dump](../../docs/debug-dump.md).
3. Prints a line per scenario:

```
PASS  launch: 6 host windows in front
PASS  tile-app: 2×3 grid
PASS  tile-app again: shape changed to 3×2
PASS  undo: back to the 2×3 grid
PASS  undo again: back to where the windows started
PASS  tile-app, 5 windows: focused window has the larger slot
PASS  snap-left-half: focused window in the left half
PASS  tile-apps, two apps: one grid, grouped by app
```

A failure lists what's off, such as `Window 4211 is (0, 37, 600×500), expected
(0, 37, 576×540)`. The exit status is 0 when everything passed, 1 when a check failed, and 2 when
the run couldn't start (see below).

The host quits when the run ends, even after a failure. If the harness dies, the
host notices and quits too.

## What it needs

- **An unlocked screen.** While the Mac is locked, macOS counts no window as
  visible, so the host could never say it's ready. The harness checks first
  and stops with exit code 2: `The screen is locked`.
- **Ruta Dev running**, from `make run`. Only the debug build answers the URLs.
- **Accessibility allowed for Ruta Dev.** The harness reads this from the dump
  and says so if it's missing.
- **The default Tiling settings.** The expected layouts assume them: 2×3 for
  six windows, the focused window taking the larger slot for five, and a
  second press changing the shape. Before it touches anything, the harness
  reads the `grid` section of Ruta Dev's `config.json`. If the uneven strategy,
  max rows or columns, cell aspect, empty cell penalty, ordering or cycle on
  repeat differ from the defaults, it stops with exit code 2 and names what's
  different, such as `Ruta Dev has max rows 4 (default 3)`. Put them back in
  Settings > Tiling and run again.

The host needs no permissions. Expected frames use the gaps in
`~/Library/Application Support/Ruta Dev/config.json`, read as the app reads them:
none where it sets none, and none on every screen edge when `screenEdge` leaves
one out or has a value that isn't a number.

## Tiling across apps

`run.sh` wraps the host program twice, as `WindowHost.app` and `WindowHost2.app`,
with the bundle IDs `com.curtisolson.ruta-e2e-host` and
`com.curtisolson.ruta-e2e-host2`. To Ruta they're two apps. After the single-app
scenarios, the harness starts the second one, brings the first back to the
front and sends `ruta-dev://run?command=tile-apps&apps=<host>,<host2>`: Pick
Apps to Tile's command. It then checks that the eight windows (five and three)
form one grid, and that they're grouped by app: the first app's windows fill
the slots first, the second's follow.

Tiling every window (`tile-all`) has no scenario. It would move your own
windows, which this harness promises not to. The app's unit tests cover its
scope and ordering instead.

## Reading the dump

The harness reads the dump's `schemaVersion` 1 and the next, 2, and ignores any
key it doesn't know (such as a list of skipped windows), so the dump can grow
without breaking it. Anything newer is refused.

## How it waits

Nothing sleeps and polls. It waits for the host to print `ready` (the host
orders its windows to the front whether or not macOS lets it take focus, so
that never depends on focus), and for Ruta
to replace `windows.json` (a file watch on its folder). Each wait has a
deadline, so a missing event fails with a message instead of hanging.

## Without a desktop

The checks run on hand-written dumps, with no windows and no Ruta:

```sh
make e2e-test
```

## Layout

| Path | Purpose |
|---|---|
| `Sources/E2ECheck` | The dump's shape, the expected layouts and the checks. Pure. |
| `Sources/E2EDriver` | Launches the host, sends commands, waits for dumps. |
| `Sources/ruta-e2e` | The command. |
| `WindowHost` | The host app. |
| `run.sh` | Builds everything, wraps the host twice as signed apps, runs the driver. |

This is a package of its own, apart from RutaKit. Nothing in the app depends on it.
