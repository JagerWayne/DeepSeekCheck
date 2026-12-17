# DeepSeekCheck

Windows tray icon and draggable floating window showing your DeepSeek API balance, with optional telemetry (paid/free split, spend, burn rate, runway, API latency). Toggle items and the refresh interval (15s / 30s / 1min / 5min) from the right-click menu.

## Setup

1. Create an API key at https://platform.deepseek.com.
2. Save it encrypted to `api.txt` (Windows DPAPI: only your Windows user can decrypt it). In PowerShell, in this folder:

   ```powershell
   Read-Host "API key" -AsSecureString | ConvertFrom-SecureString | Set-Content api.txt
   ```

3. Double-click `run.bat`.

Menu choices, window position and transparency are saved to `settings.ini` next to the script. `api.txt` and `settings.ini` are git-ignored. As a fallback the script also reads the `DEEPSEEK_API_KEY` environment variable.

Uses the official `GET https://api.deepseek.com/user/balance` endpoint.
