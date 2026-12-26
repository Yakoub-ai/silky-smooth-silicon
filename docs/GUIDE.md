# Silky guide

How to install Silky, set it up, and what each part does. For a short overview, see the [README](../README.md).

- [Before you start](#before-you-start)
- [Install](#install)
- [Set up, step by step](#set-up-step-by-step)
- [Permissions](#permissions)
- [What each screen does](#what-each-screen-does)
- [What Clean Up removes](#what-clean-up-removes)
- [Update or uninstall](#update-or-uninstall)
- [If something doesn't work](#if-something-doesnt-work)

## Before you start

You need a Mac with Apple Silicon and macOS 14 or later. Every release is tested on macOS 15 and 26. It's built for macOS 14 too, but GitHub no longer offers a macOS 14 test Mac, so that version is not tested there. To check, open the Apple menu and choose **About This Mac**. "Chip" should say Apple M1 or later. If it says "Processor: Intel", Silky won't run.

You don't need any developer tools.

## Install

1. Open **Terminal**: press Command-Space, type `Terminal` and press Return.
2. Paste this line and press Return:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/Yakoub-ai/silky-smooth-silicon/main/install.sh | bash
   ```

3. Answer two questions with `y` or `n`:
   - **Switch power modes without typing your password?** If you say yes, type your Mac password once. Terminal shows nothing while you type; that's normal.
   - **Start Silky when you log in?**
4. Silky starts and opens its **Get Started** screen. Its icon appears at the top right of your screen.

To check that everything is in place, run:

```bash
curl -fsSL https://raw.githubusercontent.com/Yakoub-ai/silky-smooth-silicon/main/install.sh | bash -s -- --check
```

If the installer says the `silky` command isn't in your path, it also prints one line to run. You only need that to use Silky in Terminal; the app works without it.

You can also install from the disk image, which doesn't include the `silky` command, or build from source. Both are in the [README](../README.md#install).

## Set up, step by step

The Get Started screen lists these steps. Do the ones you want, in any order.

<img src="get-started.png" width="560" alt="The Get Started screen with six steps, each with a button">

1. **Use the recommended power modes.** Low Power Mode on battery, full speed when plugged in. macOS switches between them itself.
2. **Switch modes without a password.** Without this, every change asks for your password.
3. **Open Silky when you log in.** If macOS asks, turn on Silky under System Settings, General, Login Items & Extensions.
4. **Get alerts.** A notification when less than 20 GB is free, or when a new version is out. macOS asks you to allow notifications.
5. **Free up space.** Opens Clean Up. Check the list, untick what you want to keep, click **Clean** and confirm.
6. **Reduce background work.** Opens Tune-Up. Go through the orange items first.

To open this screen again, click the Silky icon, then **Settings…**, then **Get Started** in the sidebar.

## Permissions

Silky asks for access only when a feature needs it. If you say no, everything else keeps working.

| What you see | When | Why |
| --- | --- | --- |
| Your Mac password | Changing a power mode or the GPU memory limit, unless you allowed it without a password. Also when turning that on or off | macOS lets only administrators change these |
| Access to **Documents** | First time you open Clean Up, Tune-Up or Report, if you have projects there | To look for old builds in project folders |
| Access to **Downloads**, **Desktop** and **Documents** | After you click **Look for Files** in Clean Up | To list old and large files |
| Control of **Finder** | First time you empty the Trash from Silky | Finder does the emptying, so Silky doesn't need access to your whole disk |
| **Notifications** | When you turn on alerts | To tell you about low storage and new versions |
| Changing other apps, or their data | When you uninstall an app | macOS protects apps from each other |
| Login Items notice | When you turn on opening at login | macOS tells you when an app adds itself |

Silky never asks for Full Disk Access.

**If you clicked Don't Allow** and changed your mind, open System Settings, then **Privacy & Security**, then **Files & Folders**, and turn on the folder under Silky Smooth Silicon. Clean Up shows a lock and a button to that page when a folder is blocked.

After an update, macOS may ask again. That's because Silky isn't signed with a paid Apple Developer ID.

When you use the `silky` command, macOS asks on behalf of Terminal instead.

## What each screen does

### The menu

Click the icon to switch modes, see memory and storage, and turn on Keep Awake.

| Mode | What changes | Good for |
| --- | --- | --- |
| Battery | Low Power Mode on, no background updates during sleep, slightly dimmer display | Long days away from a charger |
| Balanced | Apple's defaults | Everyday use |
| Performance | High Power Mode where the Mac has it. Doesn't sleep by itself when plugged in | Video, builds, games, AI models |

On a laptop, you choose one mode for battery and one for the power adapter. On a desktop Mac there is one row, and Battery is called Low Power.

**Keep Awake** stops the Mac from sleeping during a long task. The display can still turn off. It pauses on battery, so it can't drain it.

Memory and Storage show how full each one is. The bar turns yellow, then red, when there's little left. If the Mac gets hot, the menu says so.

### Clean Up

Finds large files, old files, old builds, temporary files and caches, and can empty the Trash. See [What Clean Up removes](#what-clean-up-removes).

### Memory

Lists the apps that use the most memory. **Quit** works like choosing Quit in the app, so you can still save your work. A nearly full memory bar is normal; the text at the top says when it's a problem.

**Apps you're not using:** if you haven't used an app for 4 hours, it's listed at the top with one button to quit them all. Silky counts only time your Mac is awake, starting when Silky opened, and leaves out apps that are busy in the background. It never quits anything by itself.

**Background programs** that aren't part of macOS have a **Stop…** button. They can't ask you to save, and some start again by themselves. If you don't know what one does, leave it.

### Uninstall Apps

<img src="uninstall-apps.png" width="560" alt="The Uninstall Apps screen with each app's size and when it was last opened">

Dragging an app to the Trash leaves its settings and data behind. **Uninstall…** finds those too, shows you exactly what they are, and moves everything to the Trash. If you change your mind, open the Trash, right-click the item and choose **Put Back**.

- Quit the app first.
- Silky only takes files that carry exactly the app's name or identifier, so an app may leave a few others behind.
- If an app came with its own uninstaller, use that. This matters most for security, VPN and audio software.
- Apple's own apps aren't listed; macOS doesn't allow removing them.

### Tune-Up

<img src="tune-up.png" width="560" alt="The Tune-Up screen, listing checks with buttons to fix them">

A green tick means done, orange means it's worth fixing, and a dotted circle is only a suggestion. Apple doesn't let apps change some settings, so Silky opens the right page and tells you what to do there.

To keep Spotlight out of a project folder, click **Exclude…**. Silky opens the settings page and shows the folder in Finder. Click **Search Privacy** at the bottom of that page and drag the folder in.

### Report

A read-only health check as text, handy when asking someone for help. It can include folder names from your Mac, so read it before you share it.

### Settings

| Setting | What it does |
| --- | --- |
| Open at login | Starts Silky with your Mac |
| Switch modes without a password | Adds a rule for six power settings and the GPU memory limit, and nothing else. Turn it off to remove the rule |
| Alerts | Notifies you, at most once a day, when less than 20 GB is free, and when a new version is out |
| Check for updates every day | Asks GitHub for the latest version number |
| GPU memory limit | Lets the graphics chip use more of the memory, for large AI models. Leaves less for apps, and goes back to normal when you restart. Leave it on the default if you're not sure |
| Look for old and large files | Turns that part of Clean Up on or off |
| Project folders | Where Clean Up looks for old builds. Common places such as `~/Code`, `~/Developer` and `~/Documents/GitHub` are included |
| Restore | Puts your power settings back to how they were before Silky |
| Uninstall… | Removes Silky and everything it added |

## What Clean Up removes

Nothing is removed until you click **Clean** and confirm.

<img src="clean-up.png" width="560" alt="The Clean Up screen with large files, old files, old builds and caches">

| Group | What it lists | Ticked for you | What happens |
| --- | --- | --- | --- |
| Large files | Files of 500 MB or more in your home folder, whatever their age | Never | Moved to the Trash |
| Old files | Items in Downloads and on the Desktop not changed or opened for 90 days, or 14 days for installers | Never | Moved to the Trash |
| Old builds | Build folders that a project can recreate | If the project hasn't been used for 14 days | **Deleted permanently** |
| Temporary files | Files that apps left in the temporary folder and nothing used for 7 days | Yes | **Deleted permanently** |
| Caches | Files that apps and developer tools download or create again | Only the well-known, safe ones | **Deleted permanently** |

Files in the Trash still take up space. When you're sure, click **Empty…** next to Trash. That can't be undone.

Good to know:

- Items under 1 MB are hidden, and so are unknown app caches under 50 MB.
- Large files inside apps, photo libraries, hidden folders and Library aren't listed, because removing them could break something.
- For old files, Silky looks only at the top level of Downloads and Desktop. A folder counts as old when nothing inside it changed.
- Folders with a git project in them are never listed as old files.
- Caches of browsers, Xcode, VS Code, Slack and Discord can only be cleaned while the app is closed.
- Never listed: Apple's own caches, build folders with files that git tracks, and JetBrains and Android Studio caches, which hold your file history.
- Clearing caches frees space. It doesn't make the Mac faster on its own, and apps may be slower the first time you open them again.

To search another folder for old builds, click **Settings**, then **Add Folder…**.

## Update or uninstall

**Update:** Silky checks once a day. When a new version is out, the menu shows an **Update** button. Silky downloads it from GitHub, checks it, closes and opens again. Your settings stay.

To check now, open **Settings** and click **Check Now**, or run `silky update`. Running the install line again also works. To stop the daily check, turn it off in Settings.

**Uninstall:** in Silky, open **Settings**, then click **Uninstall…**. Or run `silky uninstall`. Both restore your power settings and remove the app, the command, the password-free rule and Silky's own settings.

## If something doesn't work

| Problem | What to do |
| --- | --- |
| I can't see the icon | The menu bar may be full, or the icon may be behind the notch. Quit another menu bar app. If Silky isn't running, open it from Applications |
| "Silky can't be opened" or "Apple could not verify" | This happens with the disk image. Open System Settings, then Privacy & Security, scroll down and click **Open Anyway**. The one-line install avoids it |
| It asks for my password every time | Open **Get Started** and click **Allow** next to "Switch modes without a password" |
| "The password-free rule needs a security update" | Click **Update**. It replaces an older, broader rule |
| "Couldn't check for updates" | Check your internet connection and try again |
| "macOS doesn't let Silky use Finder" | Open System Settings, Privacy & Security, Automation, and turn on Finder under Silky Smooth Silicon |
| "macOS did not allow it" when uninstalling | Turn on Silky under Privacy & Security, App Management. Or drag the app to the Trash in Finder, which can ask for your password |
| No alerts arrive | Check that Silky is allowed in System Settings, Notifications |
| Clean Up shows a lock | macOS is blocking that folder. Click **Open Settings…**, turn it on, then click **Scan Again** |
| My project's builds aren't listed | Add its folder under Settings. A build folder is listed only if the project file that recreates it is next to it |
| "Some files are in use or protected" | Quit the app that uses them and try again |
| There's no High Power Mode | Only some Macs have it. Performance still works on the others |
| `silky: command not found` | Run the line the installer printed, then open a new Terminal window. Or run `~/.local/bin/silky` |
| My power settings are wrong | Open **Settings** and click **Restore**, or run `silky reset` |

Still stuck? [Open an issue](https://github.com/Yakoub-ai/silky-smooth-silicon/issues) with your macOS version, your Mac model and what you expected to happen.
