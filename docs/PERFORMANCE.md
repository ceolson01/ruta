# Performance

Ruta does nothing until you use it: no timers, no polling, so it uses no CPU at rest. A command
takes a few milliseconds of Ruta's own time, plus however long the apps involved take to
answer.

To see where the time goes, record Ruta Dev while you use it:

```sh
make profile                   # 30 seconds
make profile PROFILE_TIME=2m   # longer
```

Press hotkeys, tile, and drag windows while it records. The recording then opens in
Instruments, and stays in `.build/profiles/`.

| Track | What it shows |
|---|---|
| Points of Interest | Each command, drop, size restore and drag, from the moment it's queued until it's done, and how it went |
| os_signpost | The steps inside: each app's windows read or moved, with the app and what was found (`ax`); each notification an app sent (`events`); each mouse event (`input`) |
| Time Profiler | Where Ruta's CPU time went, by function |
| Hangs | Any moment Ruta's main thread was stuck for 250 ms or more |

A slow command is almost always one slow app: look for the long `Read windows` or
`Move windows` interval inside it. If Ruta is ever busy while you're not using it,
`AX notification` shows which app keeps waking it.

Without Instruments, Activity Monitor shows Ruta's CPU and memory, and Console ▸ Crash Reports
has a report if it ever crashes or hangs.

The marks are signposts (`Sources/RutaCore/Support/Signposts.swift`). They cost next to nothing
unless something is recording them, so Release builds keep them too.
