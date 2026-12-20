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
   They're the only windows touched: it never moves yours.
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
```

A failure lists what's off, such as `Window 4211 is (8, 45, 600×500), expected
(8, 45, 565×528)`. The exit status is 0 when everything passed.

The host quits when the run ends, even after a failure. If the harness dies, the
host notices and quits too.

## What it needs

- **Ruta Dev running**, from `make run`. Only the debug build answers the URLs.
- **Accessibility allowed for Ruta Dev.** The harness reads this from the dump
  and says so if it's missing.

The host needs no permissions. Expected frames use the gaps in
`~/Library/Application Support/Ruta Dev/config.json`, or 8 pt where it sets none.

## How it waits

Nothing sleeps and polls. It waits for the host to print `ready`, and for Ruta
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
| `run.sh` | Builds everything, wraps the host as a signed app, runs the driver. |

This is a package of its own, apart from RutaKit. Nothing in the app depends on it.
