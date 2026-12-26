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

Silky is a free menu bar app. You need a Mac with Apple Silicon (M1 or later) and macOS 14 or later. Intel Macs cannot run it.

- **Longer battery life or full speed:** pick a mode for battery and another for the power adapter. Your Mac switches by itself.
- **More free space:** find caches, old builds, large files and forgotten downloads, and remove only what you choose. Uninstall apps with their leftovers, and get an alert when storage runs low.
- **More free memory:** see which apps use the most, and quit the ones you haven't used for hours.
- **Less background work:** check Spotlight, login items, visual effects and more.

It includes a command line tool, `silky`, for the same jobs.

**New here?** The [guide](docs/GUIDE.md) covers installing, setting up, permissions, every screen and fixing problems.

[Install](#install) · [Set up](#set-up) · [What it does](#what-it-does) · [Command line](#command-line) · [Safety](#safety) · [Development](#development)

## Install

Open Terminal, paste this and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/Yakoub-ai/silky-smooth-silicon/main/install.sh | bash
```

This downloads the latest release, checks it, puts the app in Applications, adds the `silky` command and starts the app. It asks whether you want to switch modes without a password, and whether to start at login. When a new version is out, Silky tells you and updates with one click. You can [read the script](install.sh) first.

You need a Mac with Apple Silicon (M1 or later) and macOS 14 or later. Every release is tested on macOS 15 and 26. It's built for macOS 14 too, but GitHub no longer offers a macOS 14 test Mac, so that version is not tested there.

After an update, macOS may ask again for access to Documents, Downloads or Desktop. That happens because the app isn't signed with an Apple Developer ID.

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

This installs only the app, not the `silky` command for Terminal.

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
4. Get alerts when storage runs low or a new version is out.
5. Free up space with Clean Up.
6. Reduce background work with Tune-Up.

Silky asks for access only when a feature needs it, and never for Full Disk Access:

| Access | Used for |
| --- | --- |
| Your password | Changing power modes, unless you allow it without one |
| Documents, Downloads, Desktop | Finding old builds in your projects, and old and large files after you click **Look for Files** |
| Finder | Emptying the Trash |
| Notifications | Alerts, if you turn them on |
| Other apps | Uninstalling an app |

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

Lists large files, old files, old builds, temporary files and caches with their sizes. You choose what goes, and nothing is removed until you confirm.

- **Large files** are files of 500 MB or more in your home folder.
- **Old files** are items in Downloads and on the Desktop not used for 90 days, or 14 days for installers.
- Large and old files are never ticked for you, and they go to the Trash.
- **Old builds, temporary files and caches** are deleted permanently, because your tools and apps create them again.

How it decides:

- A build folder is listed only if the project file that recreates it is next to it, and never if git tracks files in it.
- `build`, `dist` and `target` are listed only when git ignores them.
- Projects used in the last 14 days start unticked, and so do Python environments and app caches Silky doesn't recognise.
- Skipped completely: Apple's own caches, and JetBrains and Android Studio caches, which hold your local file history.

<img src="docs/clean-up.png" width="560" alt="The Clean Up screen, listing large files, old files, old builds and caches with sizes and checkboxes">

Clearing caches frees space. It doesn't make a Mac faster on its own, and the next build or download takes longer, so do it when you need the room.

### Memory

Shows which apps use the most memory, counting their helper processes, with a Quit button that lets apps ask about unsaved work. Apps you haven't used for 4 hours can be quit together. Background programs have a Stop button.

### Uninstall Apps

Shows each app's size and when you last opened it. Uninstalling moves the app, its settings and its leftover files to the Trash.

### Tune-Up

Checks Spotlight, iCloud, login items, visual effects, Apple Intelligence, storage, leftover test browsers and Claude Code history. Apple doesn't let apps change some of these, so Silky opens the right settings page.

For Spotlight, it reports what is really indexed. Folders that start with a dot, such as `.build`, are never indexed and need no action.

### Keep Awake

Stops the Mac from sleeping during long tasks while it's plugged in. On battery it pauses.

## Command line

If Terminal says `silky: command not found`, run this once and open a new window:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zprofile
```

You can also type `~/.local/bin/silky` instead of `silky`. The app works either way.

```bash
silky status                    # power, memory and storage
silky mode auto                 # recommended modes
silky mode battery              # change the power source in use now
silky mode performance --source ac
silky gpu 80                    # let the GPU use 80% of memory, until restart
silky reset                     # restore your power settings

silky clean                     # list builds and caches
silky clean --files             # also list old and large personal files
silky clean --recommended       # delete the ticked items (asks first)
silky folders add ~/Work        # also look for old builds here
silky trash --empty             # empty the Trash (asks first)
silky apps                      # installed apps, size and last use
silky apps remove "/Applications/Name.app"   # asks first

silky audit                     # read-only health check
silky spotlight                 # which project folders are indexed
silky optimize --help           # individual fixes
silky permissions install       # switch modes without a password
silky update                    # install the latest version
silky uninstall                 # remove Silky
silky help
```

To see what a command would change without changing it, add `--dry-run`. It works with `mode`, `gpu`, `reset`, `clean`, `trash`, `apps remove`, `optimize`, `permissions` and `uninstall`.

`silky clean --recommended`, `silky trash --empty` and `silky apps remove` ask you to confirm. Add `--yes` to skip that question, for example in a script.

## Safety

- **Password-free switching** is optional. Silky adds a tightly limited administrator rule so it can change six power settings and the GPU memory limit, and nothing else. Those power settings are changed with `pmset`, the macOS power tool. Before the rule is installed, Silky checks it with `visudo`, the tool that verifies administrator rules. Without the rule, a mode change asks for your password once.
- **Undo:** Silky saves your power settings before its first change. `silky reset` restores them.
- **Privacy:** Silky connects only to GitHub: once a day to ask for the latest version number, and to download updates. It sends nothing about you or your Mac. You can turn the daily check off in Settings.
- **Low overhead:** readings only update while the menu or window is open.

## Development

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for how the code is organised, how to add a cache or a command, and how to make a release.

## License

MIT. See [LICENSE](LICENSE).
