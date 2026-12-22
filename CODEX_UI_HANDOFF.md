# RivalRooms UI redesign — Codex handoff

Work on ui-redesign, not main. User states permission to reproduce JindoBlu's 2 Player Games: The Challenge and 1 2 3 4 Player Games UI. Use the uploaded reference recording/screenshots (ask user to attach to Codex if unavailable). Latest request prioritizes faithful reference colors over earlier no-blue preference. Do not invent unseen reference screens or assume exact assets are available.

## Current state
Commit f75d911d72c758f395834e915e1820e3f852aaed changes mobile/lib/features/local_games/local_games_hub_screen.dart to a compact light catalogue with square two-column tiles, existing GameThumb art, uppercase labels, existing game launching and long-press favourites. Not compiled or tested. Existing search/category/recent UI was removed from visible catalogue; restore access via secondary controls if needed. Clean unused private members/classes and validate layout, especially count chip widths and tablets. Existing game selection does not necessarily pass selected player count into the shell: inspect and fix appropriately without changing rules.

## Required work
- Audit current branch and reference frames before editing. Back up original files via git history or branch.
- Recreate separate mode picker (1P, 2P, 3P, 4P, team play, party games), compact catalogues and persistent session scoreboard. Keep 5/6-player and online features accessible.
- Use existing game registry and art, replace art only with authorized supplied assets or original matching artwork. No emoji placeholders, generic AI visuals, excessive cards or gradients.
- Recreate instructions, difficulty selection, ready/start, 3-2-1-GO, pause, turn overlays, results and replay. Use game-specific layouts with correct rotated player controls and shared arena.
- Guest-first launch without mandatory login; preserve auth and online paths.
- Preserve all games, rules, LAN, online rooms, contest and ad integrations. Keep rewarded ads opt-in and ads away from active controls.
- All eligible offline and online wins count on lifetime leaderboard. Distinguish session wins from game points; use unique match IDs and idempotent sync, proper winner attribution; preserve contest verification.
- Keep app package, version, signing, ad IDs and backend endpoints unchanged. Avoid backend changes without documenting need.
- Centralize design tokens; responsive on small phones and tablets; preserve landscape where required.
- Run flutter pub get, dart format, flutter analyze, flutter test from mobile. Fix regressions; report real outputs. Capture before/after screenshots for home, catalogue, instructions, countdown, gameplay, results, leaderboard and settings. Open PR to main only after review; do not merge automatically.

## Acceptance
No removed games, no rule changes, no overflow, accurate input orientation, functional navigation, score persistence, accessible touch targets, verified builds/tests. Reference fidelity must be judged against actual supplied screenshots, not a generic redesign. Existing catalogue commit is only the first partial implementation, not a completed UI rebuild.
