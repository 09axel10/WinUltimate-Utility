# Bori3Design WinUltimate Utility

Removes what you do not need from Windows, cleans up regularly, and can put things back.
For Windows 11 and for Windows 10 version 1809 or newer. Nothing to install.

![Home](screenshots/home.png)

## Start

1. Download the ZIP (green **Code** button, then **Download ZIP**) and unpack it.
2. Double-click **Start.cmd** and allow admin rights.

Windows may warn you because the files come from the internet. You can read all of the code first: it is one PowerShell script, `WinUltimate.ps1`.

## What it does

- **Home**: one search box for the whole app, ready-made setups for gaming, privacy, work or a light laptop (they only tick options, you look before you apply), and a before and after comparison of space, memory, running programs and startup.
- **Clean up**: old temporary files, logs, crash reports, browser and game caches, startup programs, and leftovers of removed programs such as dead shortcuts, empty folders and old installer files. Click a line to see exactly which files it covers.
- **Remove and tweak**: preinstalled apps, ads, tracking, AI features, background services, startup tasks, desktop, taskbar and File Explorer settings, extra security, and entries in the right-click menu. Filter buttons show one subject at a time. Click a line to see exactly what it touches.
- **Add back**: reinstalls apps and turns features on again, even if another tool removed them.
- **Install programs**: pick from more than 80 well-known programs and install them in one go. Save your list and open it on a new PC.
- **Uninstall programs**: removes several programs one after another with their own uninstallers, then shows folders and registry entries they left behind. Also removes Store apps and drivers no device uses.
- **Disk space**: shows which folders and files take up the most room. It never deletes anything.
- **Check and repair**: fix the internet connection, Windows Update, broken icons and the Microsoft Store; health report, wear and temperature of your drives, battery health, duplicate files, browser extensions, virus scan, drive check, Windows repair; a smoothness check and a slow startup report; choose a DNS server, back up drivers and put them back, remove a Windows update, back up all of Windows. **Update programs** shows the old and new version so you choose what to update. **App permissions** shows which apps can use your camera, microphone and location, with a switch for each. **Restore points** makes, shows and deletes them. **Delete files for good** writes over private files before deleting them. For experts: look inside, open, convert and split Windows setup files (WIM and ESD).
- **Settings**: language, a button that looks for a new version, daily automatic cleaning, saving your choices to a file, folders that are never cleaned, extra cleaning rules, and a history.

You only see options that fit your PC. Windows 10, Windows 11, laptops, desktops and company PCs get different lists.

| Clean up | Remove and tweak |
|---|---|
| ![Clean up](screenshots/clean.png) | ![Remove and tweak](screenshots/remove.png) |

| Install programs | Check and repair |
|---|---|
| ![Install programs](screenshots/install.png) | ![Check and repair](screenshots/tools.png) |

| Uninstall programs | Disk space |
|---|---|
| ![Uninstall programs](screenshots/programs.png) | ![Disk space](screenshots/space.png) |

## Before you use it

- Make a backup of anything important. This tool changes Windows settings and deletes files.
- **Deleted files do not go to the Recycle Bin.**
- Removed apps lose the data stored inside them. You can reinstall most of them under Add back, as long as Microsoft still offers them.
- Settings, services and tasks can be undone. Every old value is saved before it is changed, and Windows makes a restore point first when System Protection is on.
- Options under **Lowers your security** are never selected for you and ask twice.
- Windows Home ignores some policies that work on Pro and Enterprise.
- A big Windows update can turn things on again. Open the tool afterwards: **Home** shows which of your choices came back, and you can apply them again.
- Uninstalled programs cannot be undone by this tool. Leftover folders can hold saves or settings, so look inside first. They go to the Recycle Bin, unless they are too big for it.
- A removed driver is copied to `C:\ProgramData\WinUltimate\drivers` first. **Put saved drivers back** installs it again.
- **Delete files for good** cannot be undone. It works on hard disks. On SSDs and USB sticks, parts of a file can stay behind where no program can reach them; only encryption such as BitLocker protects those. Copies in backups, restore points and the cloud stay. Compressed, read-only and linked files are refused.
- Windows has one camera, microphone and location switch for all desktop programs together. Only Store apps can be blocked one by one.
- Installing a program accepts its license terms. Some programs show their own windows while they install.
- Removing a Windows update also removes its security fixes. Do it only when that update causes trouble.
- **Fix my internet** removes fixed addresses and DNS servers you set yourself, and needs a restart. Your old settings are saved to a file first.
- **Choose a DNS server** tests the connection right away and puts your old setting back if websites stop loading. **Undo everything** does not cover it: choose **Back to what you had before** in the same list.

## Privacy

There is no tracking, no account and no advertising, and nothing about you or your PC is sent to the author. The tool only goes online when you ask for it:

| When you choose | It contacts |
|---|---|
| Add back an app or a Windows feature | Microsoft, through winget, the Store or Windows Update |
| Install programs | Whoever publishes each program, through winget |
| Update programs | winget's list at Microsoft, then whoever publishes each program you update |
| Check for a new version | GitHub, for this project's newest version number |
| Quick virus scan or Repair Windows files | Microsoft, for virus definitions or repair files |
| Uninstall a program | Nobody, but the program's own uninstaller may go online |
| Choose a DNS server | Microsoft once, to test the connection. After that the company you choose sees which websites your PC looks up |
| Reset the Microsoft Store | Microsoft, when the Store opens again |
| Download rules for more apps | GitHub, for the Winapp2 list |

Undo information, history and settings stay on your PC in `C:\ProgramData\WinUltimate`.

## Remove the tool

Turn off **Clean every day** in Settings, then delete the folder you unpacked. You can also delete `C:\ProgramData\WinUltimate`, but then **Undo everything** no longer works.

## Languages

English and Spanish. The app starts in the language of Windows when it has it; change it under **Settings, Language**.

To add one, copy `languages/es.json` to a new file such as `languages/fr.json`, change `Name`, and translate the text on the right side of each line. Keep `{0}` and `{1}`: they stand for names and numbers. Save it as UTF-8. The file holds text only, never code, and anything not translated is shown in English.

![Spanish](screenshots/spanish.png)

## Command line

```powershell
powershell -ExecutionPolicy Bypass -File WinUltimate.ps1 -Preview   # list what it would do, change nothing
powershell -ExecutionPolicy Bypass -File WinUltimate.ps1 -Clean     # everyday cleaning without the window
```

## Known limits

- Tested on Windows 11 Pro. The Windows 10, laptop and company PC lists were tested by simulation only, so please report problems.
- New in 1.5 and not tried on many PCs yet: updating programs from the list, switching app permissions, deleting restore points and deleting files for good.
- New in 1.4 and not tried on real PCs yet: installing programs through this window, removing Store apps, drivers and Windows updates, putting drivers back, the full Windows backup, compressing Windows, battery health on a laptop, and the new security options.
- Undo everything, reinstalling apps, uninstalling real programs, restore points, and the repair, icon, Store, DNS, driver backup, virus scan and update tools have not been tested on many PCs yet. Start with a few items and make a backup.
- Does not work in Windows S mode, on Windows Server, or where a company blocks PowerShell scripts.
- Messages that come from Windows itself or from other programs stay in their own language.

## Credits

The code is original. Setting names and cleaning locations were checked against these projects, thank you:
[WinUtil](https://github.com/ChrisTitusTech/winutil), [tiny11builder](https://github.com/ntdevlabs/tiny11builder), [AtlasOS](https://github.com/Atlas-OS/Atlas), [ReviOS](https://github.com/meetrevision/playbook), [Win11Debloat](https://github.com/Raphire/Win11Debloat), [Sophia Script](https://github.com/farag2/Sophia-Script-for-Windows), [BleachBit](https://github.com/bleachbit/bleachbit), mCleaner, [Little Registry Cleaner](https://github.com/little-apps/LittleRegistryCleaner), [CrapFixer](https://github.com/builtbybel/CrapFixer) and [FluentCleaner](https://github.com/builtbybel/FluentCleaner).
The optional rules come from [Winapp2](https://github.com/MoscaDotTo/Winapp2) (CC BY-SA 4.0) and are not included here.

Ideas for the newer tools came from [Kudu](https://github.com/AdventDevInc/kudu), [DeepPurge](https://github.com/SysAdminDoc/DeepPurge), [Winhance](https://github.com/memstechtips/Winhance), [Dism++](https://github.com/Chuyu-Team/Dism-Multi-language) (MIT) and [Reset Windows Update Tool](https://github.com/wureset-tools/script-wureset).

Not made or endorsed by Microsoft or any of these projects.

## License

[MIT](LICENSE)
