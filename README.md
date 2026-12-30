<img src="docs/icon.png" width="96" alt="Icon of X56: a flight stick">

# X56 for Mac

Logitech has no software for the X-56 (stick and throttle) on macOS. This small menu bar program shows what every control of the device does, turns controls into keys, mouse and wheel for any application or game, and sets the colour of the lights.

Not made or supported by Logitech.

![Live view: a model of the stick and the throttle that moves with the real ones](docs/live.png)

| | |
|---|---|
| ![Mapping](docs/mapping.png) | ![Axes](docs/axes.png) |
| ![Lights](docs/lights.png) | ![Panel with the names of all controls](docs/panel.png) |

## Install
1. Download `X56-0.1.dmg` from the [latest release](https://github.com/deasek/x56-mac/releases/latest), open it and drag X56 to Applications.
2. Start X56. It lives in the menu bar; *Open X56* there shows the window.
3. Allow it to press keys: System Settings → Privacy & Security → Accessibility → X56.

Needs macOS 14 or newer. Made for Apple and Intel processors; so far it was only tried on macOS 27 with an Apple processor.

## Build and run
Needs macOS 14 or newer and Xcode (Swift 6.2 or newer). No other packages.

```bash
scripts/build-app.sh
open build/X56.app
```

The script signs the program with your own "Apple Development" certificate if it finds one (or with the one named in `X56_SIGN`). Without a certificate it still works, but macOS forgets the permission below after every build.

### The permission
Seeing the controls and setting the lights needs no permission. **Sending keys does**: macOS lets a program press keys only if it is ticked under System Settings → Privacy & Security → Accessibility. X56 shows a notice with a button until that is done; it notices the change by itself within two seconds.

## Using it
- **Live** shows both devices as a model that moves with the real ones: the stick leans, the levers and dials turn, and whatever is pressed lights up with its name. Drag to turn the model, scroll to come closer. *Panel* shows the same as a flat drawing with the names of all controls. The line at the bottom says what was moved last and where it sits.
- **Mapping** → *Add a Mapping…*: choose what should happen, then move the control that should do it. A press can *hold* the key, *tap* it once, or switch it *on/off*. An axis presses when it passes a threshold.
- **Axes**: dead zone, the point that counts as full, curve and inversion, with the live position on the curve.
- **Lights**: a colour per device and profile, shown on the model.
- **Profiles**: a profile comes into use when you choose it (menu bar or *Use Now*) or when one of its applications comes to the front. One chosen by hand stays until another application comes to the front.

Try it: open TextEdit. The included profile *Text editor* comes into use by itself; the view hat moves the cursor, the trigger is a space, button A types `a`, the pinky lever is shift, and the thumb stick moves the pointer.

Rules that avoid surprises:
- A control has to be seen at rest before it can press anything. A switch that was already on when the profile came does not fire.
- Everything that is held is let go when the profile changes, the device is unplugged, sending is switched off or the program ends.
- Nothing is sent while the window of X56 itself is in front.
- The device is shared, not taken over. **A game that reads the stick by itself still sees it**, so give such a game a profile without mappings (*Nothing mapped*), or it hears everything twice.
- Levers and dials stay where they are left, so for the pointer and the wheel it is their movement that counts, not their place.

## Profile files
One JSON file per profile in `~/Library/Application Support/X56/Profiles`. After changing one by hand: *Profiles → More → Read the Files Again*. A mistake is reported with its place, and the file is left alone.

```json
{
  "name": "Flight",
  "apps": ["com.example.game"],
  "lights": { "stick": "#FF8000", "throttle": "#0000FF" },
  "axes": { "stick.x": { "deadZone": 0.08, "curve": 0.4, "full": 0.95, "invert": false } },
  "bindings": [
    { "control": "stick.trigger", "key": "space" },
    { "control": "stick.h1.left", "key": "cmd+z", "press": "tap" },
    { "control": "stick.x", "end": "minus", "key": "a", "threshold": 0.4 },
    { "control": "stick.thumb.x", "mouseMove": "right", "speed": 900 },
    { "control": "throttle.rty3", "scroll": "down", "speed": 60 }
  ]
}
```

`apps` takes bundle identifiers, or the name of a program that has none. `press` is `hold` (standard), `tap` or `toggle`. `end` is `minus` or `plus`. `speed` is per second at full deflection, for levers and dials over their whole way. Names of controls stand at the bottom right of the live view and in `Sources/X56Core/Controls.swift`, names of keys in `Keys.swift`.

## What it cannot do: a virtual gamepad
X56 cannot appear to games as another gamepad. On macOS a virtual HID device can be made in two ways, and both need Apple's consent:
- **CoreHID** (`HIDVirtualDevice`) needs the entitlement `com.apple.developer.hid.virtual.device`. Tried on macOS 27 without it: the system refuses to create the device (the initialiser returns `nil`).
- **DriverKit** needs a system extension with its own entitlements, also granted by Apple on request.

The entitlement has to be requested in a paid developer account; [developers report waits of months](https://developer.apple.com/forums/thread/845599), and whether games would then see the result as a gamepad is not confirmed. If Apple grants it, the engine here could feed such a device. Until then: keys, mouse and wheel.

## The hardware
Two USB devices, `0738:2221` (stick) and `0738:A221` (throttle). Each shows itself twice: one part sends the controls, the other takes settings.

**Only one report is ever sent: feature report 9**, `09 00 03 R G B` padded to 64 bytes, the colour that is shown now. It is not saved; after unplugging, the device shows its own colour again. Never send report 1 (saves to the memory of the device) or report 11 / `0x0B` (calibration of the axes). `Sticks.setLight` therefore takes a colour and not bytes, and a test guards the bytes.

The layout of the input reports was read from the report descriptors and checked with reports of a real device at rest. The names of single buttons and wheels come from Logitech's manual and public notes, not yet all from pressing each one on the device; if the live view lights the wrong name, the order of the lists in `Controls.swift` is the place to change.

Facts about the protocol were taken from [x56linux by angelgnz](https://github.com/angelgnz/x56linux), [X56Linux by MNS26](https://github.com/MNS26/X56Linux) and [the RGB utility by PoDiax](https://github.com/PoDiax/X-56-HOTAS-PyQt6-RGB-utility). No code was copied from them.

## The code
| Part | What |
|---|---|
| `Sources/X56Core` | pure logic: controls, decoding, curves, engine, profiles. No system, all tested |
| `Sources/X56System` | the two doors to the system: `Sticks` (IOHIDManager), `EventPoster` (CGEvent) |
| `Sources/X56App` | menu bar item and window (SwiftUI) |
| `Sources/x56ctl` | a tool for the terminal: `watch`, `light`, `type` |

```bash
swift test
swift run x56ctl watch 20          # print what moves for 20 seconds
swift run x56ctl light stick 0000FF
```

A disk image for other people: `scripts/make-dmg.sh`. It needs a "Developer ID Application" certificate and a sign-in for Apple's notary service; what to store is written at the top of the script.

The model is made of simple shapes in `Sources/X56App/DeviceModel.swift`, after the drawings in Logitech's manual; there are no model files.

The icon is drawn by `scripts/make-icon.sh`; the outline of the stick, also used in the menu bar, is in `Sources/X56App/StickShape.swift`.

Pictures of all pages without touching the screen: `scripts/build-app.sh debug`, then `open -g build/debug/X56.app --args -snapshots /tmp/pages -look dark` (or `light`). They show a made-up flight; the device is not touched. The argument `-profilesFolder <path>` keeps such a run away from your own profiles.

## Licence
MIT, see [LICENSE](LICENSE).
