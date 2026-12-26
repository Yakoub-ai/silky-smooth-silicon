# Changelog

## 1.2.0

- Clean Up finds old files: forgotten downloads, installers and Desktop items. You pick them yourself, and they go to the Trash.
- Clean Up also lists app logs.
- A Get Started screen walks through setup the first time Silky opens.
- Silky says when macOS is blocking a folder and opens the right settings page. Before, those results were silently missing.
- A full guide: install, setup, permissions, every screen and fixing problems.

## 1.1.0

First public release.

- Separate power modes for battery and power adapter, with recommended settings in one click.
- Clean Up: old builds and caches with their sizes. Nothing is deleted until you confirm.
- Memory: the apps using the most, with Quit buttons.
- Tune-Up: Spotlight, login items, visual effects, Apple Intelligence, storage and more.
- Keep Awake for long tasks while plugged in.
- One-command install, update and uninstall. No developer tools needed.

If you used the private 1.0 version:

- `silky mode performance` now changes only the power source in use. Add `--source ac` for the old behaviour.
- Performance no longer raises the GPU memory limit. Use `silky gpu 75`, or add `--vram-pct 75`.
- Balanced now uses Apple's sleep default of 1 minute after the display turns off, not 10.
- The password-free rule from 1.0 allowed more than intended. Click Update in the menu, or run `silky permissions install`, to replace it.
