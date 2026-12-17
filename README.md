# DeepSeekCheck

See your **DeepSeek API balance** at a glance on Windows: a number on a tray icon, plus a small floating window you can drag anywhere.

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
| Drag the window | Move it. The position is remembered. |
| Left-click the tray icon | Show / hide the window |
| **Right-click** the window or tray icon | Open the settings menu |

The right-click menu lets you:

- **Open Web Console**: opens https://platform.deepseek.com/ in your browser.
- **Refresh now**, or choose how often it refreshes: every 15 s, 30 s, 1 min or 5 min.
- Turn telemetry lines on or off: paid/free split, spent this session, burn rate per hour, estimated runway, API latency.
- Set **Visibility** (window transparency, 10% to 100%).
- Keep the window **always on top**.
- **Alerts**: get warned when your balance drops to a level you pick (Off, 1, 2, 5, 10 or 20). You can choose a **sound**, a **popup + flashing window** (the icon and number also turn red while it is low), or both. **Test alert** shows you what it looks like. You are alerted once per low-balance spell, and again after a top-up and another drop.
- **Auto-update** and **Check for updates now**: see [Updates](#updates).
- **Start with Windows**: launches the app automatically when you sign in. Tick it again to turn it off.
- Hide the window or **Exit**.

Your choices are saved automatically in `settings.ini`.

## Updates

The version is shown at the top of the right-click menu. With **Auto-update** ticked (the default), the app checks this GitHub repo shortly after it starts and every 6 hours. When there is a newer version it downloads `DSBalance.ps1`, keeps your old one as `DSBalance.ps1.bak`, and restarts itself. Untick Auto-update to only get a notice, then use **Check for updates now** when you want it.

Updates replace `DSBalance.ps1` only, so your key (`api.txt`) and settings stay untouched. Any edits you made to that file are overwritten. If an update misbehaves, rename `DSBalance.ps1.bak` back to `DSBalance.ps1`.

## Good to know

- **Your key stays private.** It is stored encrypted in `api.txt` using Windows DPAPI, so only your Windows user on this PC can read it. `api.txt` and `settings.ini` are never uploaded to GitHub. If you copy the folder to another PC, you'll simply be asked for the key again.
- **Burn rate and runway** need a few minutes of data, because they are calculated from how your balance changes while the app runs. A top-up resets them.
- The balance comes from DeepSeek's official `GET https://api.deepseek.com/user/balance` endpoint. It may lag slightly behind your real usage.

## Troubleshooting

- **Icon shows `!`**: hover over it to see the error. Usually the key is wrong or you are offline.
- **Wrong key saved?** Delete `api.txt` and run `run.bat` again.
- **Nothing appears**: check the hidden tray icons (`^` next to the clock).
- **Stop the app**: right-click the icon > **Exit**.
