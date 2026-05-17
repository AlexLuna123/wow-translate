# WoWTranslate — Setup Guide

> Translates Chinese chat into English (and English back to Chinese) directly in WoW 1.12 Classic, using **LibreTranslate** — a free, open-source, self-hosted translation engine. No API keys or subscriptions needed.

---

## How It Works

```
WoW Chat (Chinese text)
       ↓
  WoW 1.12 Client
       ↓
  WoWTranslate.dll   ← injected via dlls.txt
       ↓  (HTTP POST to localhost)
  LibreTranslate     ← running on your PC (free)
       ↓
  Translated text pushed back into chat
```

The DLL intercepts WoW's `UnitXP` function and uses it as a message bus between the Lua addon and the C++ translation engine. LibreTranslate runs locally on port 5000 — nothing leaves your machine.

---

## Requirements

| Requirement | Notes |
|---|---|
| Windows 7/10/11 | Any version |
| Python 3.8+ | For LibreTranslate |
| Visual Studio 2022 | For building the DLL (C++ workload) |
| CMake 3.20+ | For building the DLL |
| WoW 1.12 client | With a DLL loader (e.g. `dlls.txt` method) |
| ~200 MB disk space | For zh↔en language models |

---

## Part 1 — LibreTranslate Setup

### Step 1: Install Python

Download Python 3.8 or newer from **https://www.python.org/downloads/**

> [!IMPORTANT]
> During installation, **check "Add Python to PATH"** — this is required for the startup script to work.

Verify it's working:

```powershell
python --version
# Should print: Python 3.x.x
```

### Step 2: Run the Startup Script

The easiest way — just **double-click `start_translate.bat`** in the project folder.

It will automatically:
1. Check that Python is installed
2. Install `libretranslate` via pip if not already present
3. Download the Chinese ↔ English language models (~150 MB, **one-time download**)
4. Start the LibreTranslate server on `http://127.0.0.1:5000`

> [!NOTE]
> The **first run** will take several minutes to download the language models. Subsequent launches are fast (10–30 seconds to load models into memory).

### Step 3: Verify LibreTranslate is Running

Open a new terminal and run:

```powershell
curl -X POST http://127.0.0.1:5000/translate `
  -H "Content-Type: application/json" `
  -d "{\"q\":\"你好世界\",\"source\":\"zh\",\"target\":\"en\"}"
```

Expected response:

```json
{"translatedText": "Hello World"}
```

If you see that, LibreTranslate is working correctly. ✅

---

## Part 2 — Build the DLL

The DLL must be compiled for 32-bit since WoW 1.12 is a 32-bit application.

### Requirements

- **Visual Studio 2022** with the **"Desktop development with C++"** workload
  - Download: https://visualstudio.microsoft.com/downloads/
- **CMake 3.20+**
  - Download: https://cmake.org/download/ (check "Add to PATH" during install)

### Build Steps

1. Open a **Developer Command Prompt for VS 2022** (search it in Start Menu), or a regular PowerShell if CMake is in PATH.

2. Navigate to the DLL folder and run the build script:

```powershell
cd c:\path\to\wow-translate\dll
build.bat
```

3. The compiled DLL will be at:

```
dll\build\bin\Release\WoWTranslate.dll
```

---

## Part 3 — Install the Addon

### Step 1: Copy the DLL

Copy `WoWTranslate.dll` into your **WoW game folder** (same directory as `WoW.exe`):

```
C:\World of Warcraft\WoWTranslate.dll
```

### Step 2: Register the DLL

Add `WoWTranslate.dll` to your DLL loader list. The exact method depends on your setup:

**`dlls.txt` method** (most common for 1.12 private servers):

Open `dlls.txt` in the WoW folder and add a line:

```
WoWTranslate.dll
```

### Step 3: Copy the Addon

Copy the entire `WoWTranslate` addon folder into your WoW AddOns directory:

```
Source:      wow-translate\Interface\AddOns\WoWTranslate\
Destination: C:\World of Warcraft\Interface\AddOns\WoWTranslate\
```

---

## Part 4 — In-Game Setup

### Enable the Addon

1. Launch WoW
2. At the character select screen, click **"AddOns"**
3. Make sure **WoWTranslate** is checked/enabled
4. Log in

### Open the Config Panel

Type in chat:

```
/wt config
```

The configuration window will open. You should see:

- **Translation Backend:** `Free (LibreTranslate)` ✅
- **LibreTranslate URL:** `(default localhost)` — leave empty to use `127.0.0.1:5000`

### Configure Translation

| Setting | Recommended Value |
|---|---|
| Enable Incoming Translation | ✅ Checked |
| From | Chinese |
| To | English |
| Enable Outgoing Translation | Optional (translates your English back to Chinese) |
| Channels | Check: Say, Yell, Whisper, Party |

Click **Save**.

---

## Daily Usage

Every time you want to play with translation enabled:

1. **Double-click `start_translate.bat`** to start the LibreTranslate server
2. Launch WoW normally
3. Keep the LibreTranslate terminal window open while playing
4. When done playing, close the LibreTranslate window

> [!TIP]
> You can minimize the LibreTranslate window — it doesn't need to be visible, just running.

---

## Troubleshooting

### "DLL not available" message in WoW

The DLL isn't loaded. Check:
- `WoWTranslate.dll` is in the WoW folder (next to `WoW.exe`)
- `WoWTranslate.dll` is listed in `dlls.txt`
- You built the DLL correctly for 32-bit

### Translations not appearing

- Make sure LibreTranslate is running (`start_translate.bat` window is open)
- Check the Translation Backend in `/wt config` shows `Free (LibreTranslate)`
- Try typing `/wt status` in chat for a status report
- Make sure the correct channels are checked in config (e.g., SAY, YELL, PARTY)

### LibreTranslate fails to start

If `start_translate.bat` crashes with a Python error:

```powershell
# Run manually to see the full error
python -m pip install -U libretranslate
libretranslate --load-only en,zh
```

### Models download fails

If the language model download fails (no internet, firewall):

```powershell
python -c "
import argostranslate.package
argostranslate.package.update_package_index()
pkgs = argostranslate.package.get_available_packages()
zh_en = [p for p in pkgs if p.from_code=='zh' and p.to_code=='en']
en_zh = [p for p in pkgs if p.from_code=='en' and p.to_code=='zh']
for p in zh_en + en_zh:
    print(f'Installing {p.from_code}->{p.to_code}...')
    p.install()
print('Done!')
"
```

### Translation quality

LibreTranslate uses offline neural models (Argos Translate). Quality is good for common Chinese↔English phrases and WoW game terminology but may not match Google Translate on complex sentences.

---

## File Reference

```
wow-translate/
├── start_translate.bat          ← Double-click to start LibreTranslate
├── dll/
│   ├── build.bat                ← Build the DLL (requires VS2022 + CMake)
│   ├── include/
│   │   └── translator_core.h   ← LibreTranslate client header
│   └── src/
│       ├── translator_core.cpp  ← HTTP client, LibreTranslate API calls
│       └── lua_interface.cpp    ← WoW UnitXP hook, Lua ↔ C++ bridge
└── Interface/AddOns/WoWTranslate/
    ├── WoWTranslate.toc
    ├── WoWTranslate.lua         ← Main addon, chat hooks
    ├── WoWTranslate_API.lua     ← DLL communication, polling
    ├── WoWTranslate_Cache.lua   ← Lua-side translation cache
    ├── WoWTranslate_Config.lua  ← Config UI panel
    ├── WoWTranslate_Glossary.lua
    └── WoWTranslate_Minimap.lua ← Minimap button
```
