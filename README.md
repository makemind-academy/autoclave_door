# autoclave-door

Opening an autoclave door under pressure, or on steam still above 80 °C, scalds the person standing at it. A lock decided by the screen fails the day the screen is wrong or the message is late. So the autoclave controller itself keeps the door locked until the chamber is at 0.0 bar and below 80 °C, and refuses an open before that naming both readings. The screen asks and shows the controller's own answers. It subscribes to `clinic://autoclave` once and is told at every report.

There is no hardware here: `autoclave/autoclave.c` is a C stand-in for the controller, the door lock and the chamber. The screen says so.

| Chamber | Open door |
|---|---|
| 0.0 bar, 22 °C, door open, Run cycle | refused: close the door first |
| 2.1 bar, 134 °C, sterilising | refused, naming 2.1 bar and 134 °C; the pressure holds until Vent |
| venting, 0.0 bar but still 80 °C or more | still refused, naming the temperature |
| 0.0 bar, 74 °C | the controller unlocks by itself; the door opens |

## What is here

- `autoclave/` — the C stand-in.
- `autoclave_server/` — Dart MCP server (`mcp_server` from pub.dev) that passes cycle, vent, open and close to the controller, shows the lock, the chamber and every answer it reports, publishes them as a resource and notifies subscribers, and serves the app's page as a `ui://` resource.
- `autoclave_door.mbd/` — the app as a folder of JSON. No build step.
- `captures/` — screenshots taken from AppPlayer by `verify.py`.
- `verify.py`, `verify.sh` — the check.

## Open it in AppPlayer

Build the controller (`cc -O2 -o autoclave autoclave.c` in `autoclave/`), then add a server app with command `dart`, arguments `run <absolute path>/autoclave_server/bin/server.dart`. The server finds its own files from where it is, so no working folder is needed.

## Verify

```bash
bash verify.sh
```

Over MCP first, the whole table (and a second cycle while one runs is refused), then on the screen for the refusal under pressure and the open after the controller unlocks.
