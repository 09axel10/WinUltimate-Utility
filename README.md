# Bori3Design WinUltimate Utility

Removes what you do not need from Windows, cleans up regularly, and can put things back.
For Windows 11 and for Windows 10 version 1809 or newer. Nothing to install.

![Home](screenshots/home.png)

## Start

1. Download the ZIP (green **Code** button, then **Download ZIP**) and unpack it.
2. Double-click **Start.cmd** and allow admin rights.

Windows may warn you because the files come from the internet. You can read all of the code first: it is one PowerShell script, `WinUltimate.ps1`.

## What it does

- **Clean up**: old temporary files, logs, crash reports, browser and game caches, startup programs, and leftovers of removed programs. Click a line to see exactly which files it covers.
- **Remove and tweak**: preinstalled apps, ads, tracking, AI features, background services, and comfort settings. Click a line to see exactly what it touches.
- **Add back**: reinstalls apps and turns features on again, even if another tool removed them.
- **Check and repair**: health report, duplicate files, virus scan, drive check, Windows repair, app updates.
- **Settings**: daily automatic cleaning, folders that are never cleaned, extra cleaning rules, and a history.

You only see options that fit your PC. Windows 10, Windows 11, laptops, desktops and company PCs get different lists.

| Clean up | Remove and tweak |
|---|---|
| ![Clean up](screenshots/clean.png) | ![Remove and tweak](screenshots/remove.png) |

## Before you use it

- Make a backup of anything important. This tool changes Windows settings and deletes files.
- **Deleted files do not go to the Recycle Bin.**
- Removed apps lose the data stored inside them. You can reinstall most of them under Add back, as long as Microsoft still offers them.
- Settings, services and tasks can be undone. Every old value is saved before it is changed, and Windows makes a restore point first when System Protection is on.
- Options under **Lowers your security** are never selected for you and ask twice.
- Windows Home ignores some policies that work on Pro and Enterprise.
- A big Windows update can turn things on again. Open the tool afterwards to see what came back.

## Privacy

There is no tracking, no account and no advertising, and nothing about you or your PC is sent to the author. The tool only goes online when you ask for it:

| When you choose | It contacts |
|---|---|
| Add back an app or a Windows feature | Microsoft, through winget, the Store or Windows Update |
| Update all apps | Whoever publishes each app, through winget |
| Quick virus scan or Repair Windows files | Microsoft, for virus definitions or repair files |
| Download rules for more apps | GitHub, for the Winapp2 list |

Undo information, history and settings stay on your PC in `C:\ProgramData\WinUltimate`.

## Remove the tool

Turn off **Clean every day** in Settings, then delete the folder you unpacked. You can also delete `C:\ProgramData\WinUltimate`, but then **Undo everything** no longer works.

## Command line

```powershell
powershell -ExecutionPolicy Bypass -File WinUltimate.ps1 -Preview   # list what it would do, change nothing
powershell -ExecutionPolicy Bypass -File WinUltimate.ps1 -Clean     # everyday cleaning without the window
```

## Known limits

- Tested on Windows 11 Pro. The Windows 10, laptop and company PC lists were tested by simulation only, so please report problems.
- This is a first version. Removing and reinstalling apps, restore points, and the repair, virus scan and update tools have not been tested on many PCs yet. Start with a few items and make a backup.
- Does not work in Windows S mode, on Windows Server, or where a company blocks PowerShell scripts.
- The text is in English only.

## Credits

The code is original. Setting names and cleaning locations were checked against these projects, thank you:
[WinUtil](https://github.com/ChrisTitusTech/winutil), [tiny11builder](https://github.com/ntdevlabs/tiny11builder), [AtlasOS](https://github.com/Atlas-OS/Atlas), [ReviOS](https://github.com/meetrevision/playbook), [BleachBit](https://github.com/bleachbit/bleachbit), mCleaner, [Little Registry Cleaner](https://github.com/little-apps/LittleRegistryCleaner), [CrapFixer](https://github.com/builtbybel/CrapFixer) and [FluentCleaner](https://github.com/builtbybel/FluentCleaner).
The optional rules come from [Winapp2](https://github.com/MoscaDotTo/Winapp2) (CC BY-SA 4.0) and are not included here.

Not made or endorsed by Microsoft or any of these projects.

## License

[MIT](LICENSE)
