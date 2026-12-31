# Panel

[Türkçe](README.md) · **English**

Panel turns the edges and corners of your MacBook trackpad into shortcuts. Slide a finger along an edge or rest it in a corner to change the volume, skip through a video, open an app or lock your Mac. You choose what each gesture does. It also comes with a search bar, clipboard history, keyboard shortcuts for anything you like, screenshots you can paste right away, and a switch that keeps your Mac awake. Panel works in English and Turkish.

These are the gestures you start with:

| Where | How | What happens |
| --- | --- | --- |
| Left edge | Up / down | Screen brightness |
| Right edge | Up / down | Volume |
| Top edge | Right / left | Skips the current video or music forward / back |
| Bottom edge | Left to right | Quits all open apps |
| Bottom edge | Right to left | Shuts down your Mac |
| Top-left corner | Hold | Locks your Mac |
| Top-right corner | Hold | Opens the screenshot tool, ready to take a photo |

![Indicators that open from the notch](docs/hud.png)

## Install

You need macOS 14 or later. Panel runs on Apple silicon and Intel Macs.

1. Open **Terminal**: press ⌘ Space, type "Terminal" and press Return.
2. Paste this line and press Return:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/ttallhha0/panel/main/install.sh | bash
   ```

3. When Panel opens, macOS asks whether it may control **loginwindow**. Allow it if you want a gesture that shuts down or restarts your Mac. macOS may also ask once for access to your screenshot folder.

If you download the zip in a browser instead, macOS may refuse to open the app because it isn't notarized by Apple. Installing with the command above avoids this.

## Using it

- Use one finger and start at the **very edge** of the trackpad.
- **When skipping**, you see where you're going on screen. Panel jumps there when you pause or lift your finger. The same movement skips further in a longer video.
- **When swiping to run an action**, start at one end of the edge and go past the middle. Lift your finger when the bar is full, and the action runs.
- **In a corner**, rest your finger for half a second. The action runs by itself when the bar is full. You don't need to click.
- **To cancel**, lift your finger before the bar is full.

Panel never forces apps to quit. If you have unsaved work, that app asks you about it and stays open until you answer, and shutting down waits too. Finder stays open when you quit all apps.

## Make it yours

Click the hand icon in the menu bar, then click the gesture you want to change. The list at the top right changes the language.

<img src="docs/settings.png" width="900" alt="Gestures, corners and tools">

Panel opens on **Gestures**. Each edge can work in one of three ways:

- **Slide to adjust:** screen brightness, volume, keyboard light, or skipping. Each edge has its own sensitivity.
- **Run action:** a separate action for each direction.
- **Off**

You can give each of the four corners its own action. The bottom corners start out empty because your palm can touch them. You can change the hold time here too. In a corner, actions that shut down your Mac or quit all apps always need at least 1.5 seconds, so they don't run by accident.

Actions you can choose:

| | |
| --- | --- |
| Open | An app, website, file or folder, or a shortcut from the Shortcuts app |
| Panel | Search bar, clipboard history |
| Quit | An app you choose, the front app, all apps |
| Sound and music | Play / pause, next, previous, mute sound or microphone, set the volume to a level |
| Display | Set the brightness to a level, dark / light mode, Night Shift, True Tone, screen saver, turn off display |
| Mac | Lock, screenshot, Mission Control, show desktop, keep awake, sleep, restart, shut down |

For anything else, such as Wi-Fi, Bluetooth or Focus, make a shortcut in the Shortcuts app and choose it here.

"Restore default" resets one gesture, and "Reset" resets them all.

If you can't see the icon, your menu bar may be full. Open Panel again from the Applications folder and the settings appear in a window.

## Tools

Turn these on and off under **Tools** at the top of the settings.

<img src="docs/search.png" width="640" alt="Search bar and clipboard history">

### Search bar

Press ⌘ Space. What happens depends on what you type:

- **A calculation** shows the result: `1,250*18%`, `200+18%`, `2(3+4)^2`, `sqrt 81`. Return copies it.
- **An app name** opens the app.
- **A web address** opens the site.
- Anything else searches the web with Google, DuckDuckGo, Bing or Yandex. Nothing is sent until you press Return.

Spotlight probably uses ⌘ Space on your Mac. Turn it off in System Settings → Keyboard → Keyboard Shortcuts → Spotlight and Panel takes over. You can also give Panel a different shortcut.

### Clipboard history

Choose a shortcut under Tools first; Panel starts saving copies from then on. Press it to see your last 200 copies, newest first: text, links, images and files. Type to search, move with the arrow keys, press Return, then paste with ⌘V.

- ⌘1 – ⌘9 choose one of the first nine items. ⌥⌫ removes the selected item.
- With "Paste right after choosing" on, you don't need ⌘V. macOS asks for the Accessibility permission for this.
- The list stays on your Mac and isn't encrypted. Copies that password managers mark as private aren't saved, but a password you copy from somewhere else is. You can remove it from the list.

### Keyboard shortcuts

Click "Add", press the keys you want, then choose what they do. A shortcut can open an app, website, file or shortcut from the Shortcuts app, or run any of the actions above. For example, ⌃⌥M could open Music and ⌃⌥Y could open YouTube.

The list stays closed and shows only how many shortcuts you have. Click "Keyboard shortcuts" to open it.

- A shortcut works in every app and takes those keys away from apps. Apps rarely use keys that start with ⌃⌥.
- You can't choose keys that macOS uses. If nothing changes when you press keys while choosing, macOS or another app already uses them.
- If a shortcut shuts down or restarts your Mac or quits all apps, you need to press it twice in a row.

### Keep awake

While this is on, your Mac won't sleep on its own. Choose how long: until you turn it off, 30 minutes, or 1, 2 or 4 hours. With "Let the display turn off", only the display goes dark and your Mac keeps working, which suits long jobs such as downloads.

The hand icon in the menu bar turns into a cup so you don't forget it's on. Closing the lid still puts your Mac to sleep, and quitting Panel ends it. You can also give an edge or corner the "Keep awake on / off" action.

### Screenshots

Panel copies each screenshot as soon as its file is saved, so you can paste it anywhere with ⌘V. macOS asks for access to the folder once.

A photo that Panel puts on the clipboard pastes once: the first ⌘V removes it, so a second ⌘V doesn't repeat it. If you need it again, choose it from clipboard history; the file also stays in its folder. To paste the same photo in several places, turn off "Paste each photo only once" under Tools. This doesn't apply when you paste from a menu (Edit → Paste) or to images you copy from other apps.

macOS doesn't save the file until the small preview in the corner disappears. To paste right away, turn on "Hide the preview in the corner" under Tools.

## Update and remove

To update, run the install command again. Your settings are kept. If you're coming from 1.3 or earlier, macOS may ask for permissions once more.

To remove Panel, turn off "Open at login" in the settings first, then run:

```bash
pkill -f '/Panel.app/Contents/MacOS/Panel'; rm -rf /Applications/Panel.app; defaults delete local.panel.trackpad; rm -rf ~/Library/Application\ Support/local.panel.trackpad
```

## Battery

You can leave Panel running. It does almost nothing while you're not touching the trackpad and uses about 1 milliwatt while you are (measured on an M4 MacBook Pro, where the whole computer was using 4–5 watts). "Keep awake" stops the display from turning off, which drains the battery noticeably. "Let the display turn off" reduces that.

## Known limits

- Brightness changes only on the MacBook's own display, not on external monitors.
- Skipping works with whatever macOS shows as Now Playing in Control Center. Live streams and some sites don't allow it.
- The trackpad, brightness, keyboard light, skipping, locking and appearance features use interfaces that Apple doesn't document. A major macOS update could break them.

## Build from source

You need Xcode.

```bash
git clone https://github.com/ttallhha0/panel.git && cd panel
./build.sh --install   # build, install, launch
swift test             # tests for the gesture rules
```

The gesture rules are in [GestureEngine.swift](Sources/PanelCore/GestureEngine.swift) and the actions in [Actions.swift](Sources/Panel/Actions.swift). Comments in the code are in Turkish.
