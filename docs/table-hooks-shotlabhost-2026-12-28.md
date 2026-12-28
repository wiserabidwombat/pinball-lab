# Hooks five tables need for Sling Lab and Shot Lab (28 Dec 2026)

The last step of the Sling Lab rollout. Not started: no table file has been changed for this.

Tables: The Naturalist (`Naturalist/`), Window Seat (`WindowSeat/`), Table 14 (`TableX/`), Table 15 (`TableY/`), Orbit (`Orbit/`).
None of them has a `ShotLabHost`. The protocol and its defaults are at the top of `GreyInvasionPinball/ShotLab.swift`.
Model to copy: `GreyInvasionPinball/KaijuCut/KcLab.swift` (the host starts at `extension KcTableScene: ShotLabHost`).

Each table's own thread adds, inside `#if DEBUG`:

1. **The scene conforms to `ShotLabHost`:** table name; two flippers (pivot, measured cradle spot, inlane start); set a flipper; place a ball, still and moving; reset to a bare table (no save, no kickback, no new ball on its way); the ball in play.
2. **Its shot names** (`shotLabMajorEvents`), and a call to `shotLab.event(name, at:)` wherever a shot counts.
3. **Each frame:** `shotLab.update(now:)`. While the lab runs, the scene leaves drains and new balls alone.
4. **A start on `-shotlab <table>`**, with its case in the launch switch in `LabHome.swift` (`PinballLabRoot.launchTable`). That is a shared file: add only your lines.

Notes:

- Slings are found by physics category (64, walls 2). A table with other numbers says so, and the lab tools get an entry.
- Read positions from the table's layout file. Don't copy them into lab files.
- Measure the cradle where a ball rolling onto a raised flipper comes to rest: on Claude Cut 3.5 pt off made every shot miss.
- A table that isn't 600 x 1300 also gives `shotLabWorld`, `shotLabBallRadius` and `shotLabDrains`.
- Window Seat draws through its own `WsHostView`: check that it steps in headless runs.

To check a table when its hook is in: `tools/slinglab.py <table>`, then `tools/stucklab.py <table>`.
