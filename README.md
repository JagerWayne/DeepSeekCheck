# DeepSeekCheck

See your **DeepSeek API balance** at a glance on Windows: a number on a tray icon, plus a small floating window you can drag anywhere, with a graph, spend bars, alerts and themes.

## Quick start (2 minutes)

1. **Download** this repo: green **Code** button > **Download ZIP**, then unzip it anywhere.
2. **Get an API key** at https://platform.deepseek.com (API keys page).
3. **Double-click `run.bat`.**
4. The first time, a box asks for your key. Paste it and press OK.

Done. The balance appears in the tray icon and in a floating window (bottom-right of your screen). You only paste the key once.

> Tip: Windows hides new tray icons. Click the `^` arrow next to the clock and drag the icon out to keep it visible.

## Using it

| Do this | To get this |
|---|---|
| Drag the window | Move it (it snaps to screen edges). The position is remembered. |
| Left-click the tray icon | Show / hide the window |
| **Right-click** the window or tray icon | Open the settings menu |

The window shows your balance with a **status strip** on its left edge (blue = alerts off, green = fine, amber = getting low, red = low). A small arrow shows the last change (spend or top-up), and the number flashes briefly when it changes.

### Right-click menu

- **Open Web Console**: opens https://platform.deepseek.com/ in your browser.
- **Open GitHub page**: opens this project's page (README, releases, issues).
- **Refresh now**, or choose how often it refreshes: every 15 s, 30 s, 1 min or 5 min.
- Turn lines on or off: paid/free split, spent this session, burn rate per hour, estimated runway, **peak / off-peak icon** (top-right corner: an orange lightning bolt = peak, a teal moon = off-peak, half price; peak is 01:00-04:00 and 06:00-10:00 UTC, Mon-Fri; hover it for the countdown to the next switch), API latency, **balance graph** (last 24 h) and **daily spend bars** (last 7 days).
- **Visibility**: window transparency, 10% to 100%.
- **Appearance**: theme (Dark, Light, Blue, Purple, Green), font size, **tray icon style** (a number, or a ring that fills to your balance as a % of the highest you've had), **compact** mode (number only), **fade when the mouse is away**, and **lock position**.
- **Alerts**: get warned when your balance drops to a level you pick (Off, 1, 2, 5, 10 or 20) with a **sound**, a **popup + flashing window**, or both. **Test alert** shows you what it looks like. You are alerted once per low spell, and again after a top-up and another drop.
- **Auto-update** and **Check for updates now**: see [Updates](#updates).
- **Start with Windows**: launches the app automatically when you sign in. Tick it again to turn it off.
- **Always on top**, hide the window, or **Exit**.

Your choices are saved automatically in `settings.ini`.

## Updates

The version is shown at the top of the right-click menu. With **Auto-update** ticked (the default), the app checks this GitHub repo shortly after it starts and every 6 hours. When there is a newer version it replaces `DSBalance.ps1` (keeping your old one as `DSBalance.ps1.bak`) and restarts. On that restart it downloads the matching files in the `lib` folder. Untick Auto-update to only get a notice, then use **Check for updates now** when you want it.

Your key (`api.txt`), settings (`settings.ini`) and history (`history.csv`) are never touched by an update. Any edits you made to the scripts are overwritten. If an update misbehaves, rename `DSBalance.ps1.bak` back to `DSBalance.ps1` and delete `lib\version.txt`.

### Upgrading from an older version

- **v1.1.0 / v1.2.0**: nothing to do. Auto-update brings you to the current version, including the new `lib` folder.
- **v1.0.0** had no auto-update, so upgrade once by hand: download the ZIP and copy **`DSBalance.ps1`** over your old one (you can copy the whole folder, but only that file is required). On the first start it downloads the rest (`lib` folder and `run.vbs`). Your `run.bat`, your key (`api.txt` or the `DEEPSEEK_API_KEY` variable) and any settings keep working. After that, updates are automatic.

## Files

| File | What it is |
|---|---|
| `run.bat` / `run.vbs` | Start the app (the `.vbs` avoids a console window) |
| `DSBalance.ps1` | Launcher: holds the version and keeps `lib` in sync with it |
| `lib\core.ps1` | Key, settings, history, themes |
| `lib\view.ps1` | Tray icon, floating window, graph and bars |
| `lib\alerts.ps1` | Low-credit alerts and flashing |
| `lib\update.ps1` | Auto-update |
| `lib\api.ps1` | Fetches your balance |
| `lib\menu.ps1` | Right-click menu and timers |
| `api.txt`, `settings.ini`, `history.csv` | Yours, created on first use, never uploaded |

## Good to know

- **Your key stays private.** It is stored encrypted in `api.txt` using Windows DPAPI, so only your Windows user on this PC can read it. `api.txt`, `settings.ini` and `history.csv` are never uploaded to GitHub. If you copy the folder to another PC, you'll simply be asked for the key again.
- **History** (`history.csv`) keeps balance readings so the graph, spend bars and burn rate survive restarts. It is capped in size. Delete the file to start over.
- **Burn rate and runway** are calculated from how your balance changed over the last 24 hours. A top-up resets them.
- The balance comes from DeepSeek's official `GET https://api.deepseek.com/user/balance` endpoint. It may lag slightly behind your real usage.

## For developers: releasing

1. Change `$appVersion` in `DSBalance.ps1` (keep that line exactly as it is: older versions read it).
2. Commit and push to `main`.
3. Tag the same commit `vX.Y.Z` and push the tag. Each version downloads its `lib` files from its own tag, so they always match the launcher (if the tag is missing it falls back to `main`).

For offline or local testing, set the `DSCHECK_SOURCE` environment variable to a folder containing the repo files and the launcher copies `lib` from there instead of GitHub.

## Troubleshooting

- **Icon shows `!`**: hover over it to see the error. Usually the key is wrong or you are offline.
- **Wrong key saved?** Delete `api.txt` and run `run.bat` again.
- **Nothing appears**: check the hidden tray icons (`^` next to the clock).
- **"could not get its files"** on start: you are offline, or GitHub is unreachable. Connect and start it again.
- **Stop the app**: right-click the icon > **Exit**.
