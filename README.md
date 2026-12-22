# Language Shortcuts

## ⬇️ Download

| Windows 10 / 11 | macOS 11 or newer |
|---|---|
| **[Download LanguageShortcuts-Setup.exe](../../releases/latest/download/LanguageShortcuts-Setup.exe)** | **[Download LanguageShortcuts-Mac.zip](../../releases/latest/download/LanguageShortcuts-Mac.zip)** |
| or the same file as a [zip](../../releases/latest/download/LanguageShortcuts-Windows.zip) | |

The files are not in the code list above. All versions are on the [Releases page](../../releases).

## What it does

Did you type with the wrong keyboard language? Select the text and press a shortcut. The text changes to the other language.

| You typed | You wanted | You get |
|---|---|---|
| `l;ylfu` | Thai keyboard | `สวัสดี` |
| `้ำสสน` | English keyboard | `hello` |

It is for Windows and Mac. It does not translate words, and it does not use the internet.

## Languages

You can use these languages without their keyboard on your computer:
English, Thai, Spanish (Spain and Latin America), French, Japanese, German, Italian, Portuguese (Brazil and Portugal), Russian, Ukrainian, Greek, Arabic, Hebrew.

For a different language, add its keyboard to your computer. Then you can choose it in the settings.

| You typed on an English keyboard | Language | You get |
|---|---|---|
| `canci'on` | Spanish | `canción` |
| `[etes` | French | `êtes` |
| `konnichiha` | Japanese | `こんにちは` |

[ภาษาไทย](#ภาษาไทย)

## Install

You install it one time. It starts with your computer and stays until you uninstall it.

### Install on Windows

1. Open `LanguageShortcuts-Setup.exe`. If you downloaded the zip file, open the zip first.
2. If Windows shows "Windows protected your PC", click **More info**, then **Run anyway**. The app has no paid certificate, so Windows does not know the publisher.
3. Click **OK** to install.

### Install on Mac

1. Open the zip file and drag **Language Shortcuts** into the **Applications** folder.
2. Open the app. macOS blocks it the first time, because the app is not notarized by Apple.
3. Open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway**.
4. In **Privacy & Security > Accessibility**, turn on **Language Shortcuts**. The app needs this to copy and paste the selected text.

## Use

1. Select text in a box where you can type.
2. Press the shortcut, then release the keys.

| | Default shortcut |
|---|---|
| Windows | `Win` + `Shift` + `` ` `` (the key above Tab) |
| Mac | `Command` + `Shift` + `Space` |

The app finds the direction from the text. It also switches your active keyboard, so you can continue to type. You can turn this off.

## Change the shortcut or the languages

1. Open the settings. On Windows, double-click the icon near the clock. On Mac, click **A⇄ก** in the menu bar.
2. Click the shortcut box and press 2 or more keys together. One of them must be Ctrl, Alt or Win (Mac: Command, Control or Option).
3. Choose the two languages.
4. Click **Save**.

## Uninstall

- **Windows:** Settings > Apps > Language Shortcuts > Uninstall.
- **Mac:** click **A⇄ก** in the menu bar, then **Uninstall**.

## Limits

- The app copies and pastes the text for you, then puts your old clipboard back. Windows clipboard history (Win+V) can show the original text.
- It does nothing in terminal windows.
- On Windows, it cannot change text in a program that runs as administrator.
- Japanese changes romaji to hiragana. It does not make kanji, and it cannot change kanji back. From kana to romaji it uses one spelling, for example `shi` and not `si`.
- English, Spanish and French use many of the same letters. If the text does not show its language, the app uses your active keyboard to choose the direction.
- The app can switch the active keyboard only to a keyboard that is on your computer.
- Chinese and Korean are not supported.
- Some editors copy the full line when no text is selected. Select text first.
- On Mac, you must give the Accessibility permission again after you install a new version.

## Build

- Windows: `powershell -ExecutionPolicy Bypass -File windows/build.ps1` (no SDK is necessary)
- Mac: `bash mac/build.sh`

---

## ภาษาไทย

พิมพ์ผิดภาษาใช่ไหม? เลือกข้อความแล้วกดปุ่มลัด. แอปเปลี่ยนข้อความเป็นอีกภาษาให้.
ตัวอย่าง: `l;ylfu` → `สวัสดี` และ `้ำสสน` → `hello`
ใช้ได้กับภาษาไทย อังกฤษ สเปน ฝรั่งเศส ญี่ปุ่น (โรมาจิเป็นฮิรางานะ) และภาษาอื่น.

### ติดตั้งบน Windows

1. ดาวน์โหลด [LanguageShortcuts-Setup.exe](../../releases/latest/download/LanguageShortcuts-Setup.exe).
2. ดับเบิลคลิกไฟล์ที่ดาวน์โหลด.
3. ถ้า Windows แสดง "Windows protected your PC" ให้คลิก **More info** แล้วคลิก **Run anyway**.
4. คลิก **OK**.

### ติดตั้งบน Mac

1. ดาวน์โหลด [LanguageShortcuts-Mac.zip](../../releases/latest/download/LanguageShortcuts-Mac.zip).
2. เปิดไฟล์ zip แล้วลาก **Language Shortcuts** ไปที่โฟลเดอร์ **Applications**.
3. เปิดแอป. ครั้งแรก macOS จะบล็อกแอป.
4. เปิด **System Settings > Privacy & Security** แล้วคลิก **Open Anyway**.
5. เปิดสิทธิ์ให้แอปที่ **Privacy & Security > Accessibility**.

### วิธีใช้

1. เลือกข้อความในช่องที่พิมพ์ได้.
2. กดปุ่มลัด แล้วปล่อยปุ่ม. Windows ใช้ `Win` + `Shift` + `` ` ``. Mac ใช้ `Command` + `Shift` + `Space`.

เปลี่ยนปุ่มลัดและภาษาได้ในหน้าตั้งค่า. บน Windows ให้ดับเบิลคลิกไอคอนใกล้นาฬิกา. บน Mac ให้คลิก **A⇄ก** ที่แถบเมนู.
ปุ่มลัดต้องมี 2 ปุ่มขึ้นไป. ติดตั้งครั้งเดียว แอปอยู่ในเครื่องจนกว่าคุณจะถอนการติดตั้ง.
