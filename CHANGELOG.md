# Changelog

## 1.1.2

- Switched routine frame updates to WoW unit events. Overlapping notifications now share a refresh, and idle frames no longer need a continuous update loop.
- Reduced repeated combo point layout work on Forever Rogues and refreshed Cat Form points when their target changes.
- Prepared Target text before the first target appears, including health-only targets. Empty status labels now leave more space for health values.
- Improved recovery after combat reloads and rapid target changes. Frame labels can initialize independently of healing and absorb overlays.
- Moved floating combat text to WoW animations and limited cast countdown updates to active casts.

- Kept independently styled Pet frames at their configured size when Player-frame scale changes during combat, including level-up refreshes.
- Corrected Pet styles to use the full Artistic class artwork, Blizzard Player-style chrome, and matching Flat portrait/text/color settings in live frames and previews.
- Added Pet frame support with an independent Blizzard, Artistic or Flat style dropdown under Pet > Frame.
- Pet styles remember separate settings and remain independent of Player/Target layout changes.
- Fixed native damage and power effects showing through Artistic bars on Warcraft Forever.
- Fixed missing player surnames on Warcraft Forever targets and Flat frames when Full Name is selected.
- Live target names use unmodified Forever name parts and refresh on target/name changes.

## 1.1.1

- Default Settings (For New Install's) Updated

## 1.1.0

- Added new flat layout and a few more bug fixes

## 1.0.1

- Bug and Stability Fixes 

## 1.0.0

- First release version.
