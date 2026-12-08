# Waypoint 2.8.2

This seasonal update adds an auto-expiring Christmas and New Year 2027 theme for Waypoint’s launcher icon and app shell, and speeds up the GitHub Actions build pipeline.

## Festive Christmas and New Year 2027 theme

- **Festive adaptive icon:** Waypoint’s launcher icon adds a Santa hat, champagne-gold route and brackets, holly berries, winter snowfall, and New Year starbursts, with a matching monochrome layer for Material You.
- **Two-phase seasonal visuals:** Non-world app surfaces (the opening screen, onboarding, Settings, Worlds and Saved) shift from evergreen, holly crimson and soft snow for Christmas to midnight evergreen and rising champagne-gold sparkles for New Year 2027 starting `2026-12-27 00:00 GMT`.
- **Safe on the road:** All 38 game worlds’ maps stay unaltered, ambient snowfall is never shown during active navigation or on Android Auto, reduced-motion settings are honored, and particle counts scale down on low-RAM devices.
- **Auto-disappears on 2 January 2027 at 00:00 GMT:** Both the festive icon and in-app visuals automatically revert to standard Waypoint at `2027-01-02T00:00:00Z` using your device’s UTC clock, with no network check or app update required.
- **Temporary Settings toggle:** Switch **Holiday theme** off at any time in Settings; the toggle itself disappears automatically after `2027-01-02 00:00 GMT`.

## Faster GitHub Actions CI

- Parallelized independent verification, build, release-preflight and emulator jobs immediately after repository checks, enabled Gradle build caching and 4-worker parallelism on non-signing jobs, disabled emulator animations during instrumentation smoke tests, and tightened release pickup polling. Signing remains strictly gated after all checks pass with caching disabled.

Compatible updates preserve saved places, quests and settings.
