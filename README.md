<div align="center">

<img src="docs/icon.png" width="112" alt="">

# Silky Smooth Silicon

**Your Mac's speed, battery life, memory and storage, in one menu.**

[![Tests](https://github.com/Yakoub-ai/silky-smooth-silicon/actions/workflows/tests.yml/badge.svg)](https://github.com/Yakoub-ai/silky-smooth-silicon/actions/workflows/tests.yml)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/menu-dark.png">
  <img src="docs/menu-light.png" width="340" alt="The Silky menu: power modes for battery and power adapter, memory, storage, Keep Awake, and buttons for Clean Up, Memory and Tune-Up">
</picture>

</div>

Silky is a free menu bar app for Macs with Apple Silicon (M1 and later) on macOS 14 or later.

- **Longer battery life or full speed:** pick a mode for battery and another for the power adapter. Your Mac switches by itself.
- **More free space:** find caches, old builds and forgotten downloads, and remove only what you choose.
- **More free memory:** see which apps use the most, and quit them.
- **Less background work:** check Spotlight, login items, visual effects and more.

It includes a command line tool, `silky`, for the same jobs.

**New here?** The [guide](docs/GUIDE.md) covers installing, setting up, permissions, every screen and fixing problems.

## Install

Open Terminal, paste this and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/Yakoub-ai/silky-smooth-silicon/main/install.sh | bash
```

This downloads the latest release, checks it, puts the app in Applications, adds the `silky` command and starts the app. It asks whether you want to switch modes without a password, and whether to start at login. Run it again to update. You can [read the script](install.sh) first.

**Remove it** in the app under Settings, or with `silky uninstall`. Both restore your power settings.

To choose options, add them at the end, for example `| bash -s -- --one-click`:

| Option | What it does |
| --- | --- |
| `--one-click` | Allow switching modes without a password |
| `--login-item` | Start the app when you log in |
| `--yes` | Ask nothing; extras stay off unless you add them |
| `--dry-run` | Show what would be installed |
| `--check` | Check this Mac and what is installed |
| `--cli-only` | Install only the `silky` command |
| `--uninstall` | Remove everything and restore your power settings |

If your account can't write to `/Applications`, the app goes in `~/Applications`.

<details>
<summary>Install from the disk image instead</summary>

Download the `.dmg` from [Releases](https://github.com/Yakoub-ai/silky-smooth-silicon/releases/latest), open it and drag Silky to Applications. The app isn't notarized by Apple, so macOS blocks it the first time. To allow it, open System Settings, then Privacy & Security, and click Open Anyway.

</details>

<details>
<summary>Build from source</summary>

You need Apple's free command line tools (`xcode-select --install`).

```bash
git clone https://github.com/Yakoub-ai/silky-smooth-silicon.git
cd silky-smooth-silicon
./scripts/install.sh
```

It takes the same options.

</details>

## Set up

Silky opens a **Get Started** screen the first time. Each step is optional:

1. Use the recommended power modes.
2. Allow switching modes without a password.
3. Open Silky when you log in.
4. Free up space with Clean Up.
5. Reduce background work with Tune-Up.

Silky asks for access only when a feature needs it, and never for Full Disk Access:

| Access | Used for |
| --- | --- |
| Your password | Changing power modes, unless you allow it without one |
| Documents | Finding old builds in your projects |
| Downloads and Desktop | Finding old files, after you click **Look for Old Files** |

More in the [guide](docs/GUIDE.md#permissions).

## What it does

### Power modes

macOS keeps separate settings for battery and power adapter, and switches between them itself. Silky lets you choose a mode for each.

| Mode | Settings |
| --- | --- |
| Battery | Low Power Mode, Power Nap off, dimmer display |
| Balanced | Apple's defaults |
| Performance | High Power Mode where the Mac has it. Doesn't sleep on the power adapter; still sleeps on battery |

**Use Recommended Settings** picks Battery on battery and Performance when plugged in. On a desktop Mac, Battery is called Low Power.

### Clean Up

Lists old files, old builds and caches with their sizes. You choose what goes, and nothing is removed until you confirm.

- **Old files** are items in Downloads and on the Desktop not used for 90 days, or 14 days for installers. They're never ticked for you, and they go to the Trash.
- **Old builds and caches** are deleted permanently, because your tools and apps create them again.

How it decides:

- A build folder is listed only if the project file that recreates it is next to it. Files tracked by git are never listed.
- `build`, `dist` and `target` are listed only when git ignores them.
- Projects used in the last 14 days start unticked, and so do Python environments and app caches Silky doesn't recognise.
- Skipped completely: Apple's own caches, and JetBrains and Android Studio caches, which hold your local file history.

<img src="docs/clean-up.png" width="560" alt="The Clean Up screen, listing old files, old builds and caches with sizes and checkboxes">

Clearing caches frees space. It doesn't make a Mac faster on its own, and the next build or download takes longer, so do it when you need the room.

### Memory

Shows which apps use the most memory, counting their helper processes, with a Quit button that lets apps ask about unsaved work.

### Tune-Up

Checks Spotlight, iCloud, login items, visual effects, Apple Intelligence, storage, leftover test browsers and Claude Code history. Apple doesn't let apps change some of these, so Silky opens the right settings page.

For Spotlight, it reports what is really indexed. Folders that start with a dot, such as `.build`, are never indexed and need no action.

### Keep Awake

Stops the Mac from sleeping during long tasks while it's plugged in. On battery it pauses.

## Command line

```bash
silky status                    # power, memory and storage
silky mode auto                 # recommended modes
silky mode battery              # change the power source in use now
silky mode performance --source ac
silky clean                     # list only
silky clean --old-files         # also list old files in Downloads and Desktop
silky clean --recommended       # delete the ticked items
silky spotlight                 # which project folders are indexed
silky folders add ~/Work        # also look for old builds here
silky gpu 80                    # let the GPU use 80% of memory, until restart
silky audit                     # read-only health check
silky reset                     # restore your power settings
silky help
```

Add `--dry-run` to any command that changes something.

## Safety

- **Password-free switching** is optional. The rule allows six named `pmset` settings and the GPU memory limit, matched exactly, and is checked with `visudo` before it's installed. Without it, a mode change asks for your password once.
- **Undo:** Silky saves your power settings before its first change. `silky reset` restores them.
- **Privacy:** the app makes no network connections. Only the installer does, to download the release from GitHub.
- **Low overhead:** readings only update while the menu or window is open.

## Development

```bash
./tests/run.sh              # all tests, in parallel
./tests/run.sh power clean  # some of them
```

Tests use stand-ins for `pmset`, `sudo` and other system commands, so they never change your Mac. On GitHub, each change is also installed, updated and removed on clean Apple Silicon virtual machines.

The app only shows readings and buttons. Every change goes through the `silky` command inside it, so the app and Terminal always do the same thing, and one set of tests covers both.

```text
install.sh            Downloads and installs the latest release
docs/                 The guide and screenshots
cli/silky, cli/lib/   Everything that changes the Mac, also bundled in the app
app/Sources/          SilkyCore (readings, parsing), the app, and SilkyChecks (tests)
scripts/              install.sh, build-app.sh, package.sh, make-icon.swift
tests/                Test files, stand-ins and sample Macs
```

### Make a release

Set `SILKY_VERSION` in `cli/lib/common.sh`, add the version to [CHANGELOG.md](CHANGELOG.md), then push a tag such as `v1.2.0`. GitHub tests it, builds it and publishes the release.

With a paid Apple Developer ID, `./scripts/package.sh` can also sign and notarize the app, so macOS doesn't block the disk image. The script explains the two settings it needs.

## License

MIT. See [LICENSE](LICENSE).
