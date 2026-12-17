' Starts DSBalance.ps1 with no console window (window style 0 = hidden).
dir = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
CreateObject("WScript.Shell").Run "powershell -NoProfile -ExecutionPolicy Bypass -File """ & dir & "\DSBalance.ps1""", 0, False
