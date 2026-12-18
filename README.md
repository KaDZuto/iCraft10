# iCraft10 (Pojav iOS 10)

Private R&D repository for running Minecraft Java Edition 1.4.7 on old
devices, plus the The Witcher port.

## Targets

- **iOS 10**: iPad mini 2 (iPad4,5), iOS 10.3.3, Apple A7, ARM64, 1 GB RAM.
- **Android 4.1+**: API 16, ARMv7 (primary), ARM64, x86/x86_64 for the
  emulator.
- **Build system**: [AlexiusBuilder10](https://github.com/KaDZuto/AlexiusBuilder10)
  is the required compiler/builder for both platforms.

## Current state

iCraft10 already has touch controls: virtual joystick, swipe look, attack,
place, jump, sneak, inventory and gamepad support. The current focus is:

1. **Functionality** — make the existing controls actually drive the game,
   fix launch/runtime/crash blockers, audio, saves and input.
2. **Optimization** — FPS, frame time, memory, startup time, input latency,
   size, thermals.
3. **Android 4.1+ port** — build the same game and control scheme for
   API 16 using the Android backend in AlexiusBuilder10.
4. **Rust path** — native Rust client for Minecraft 1.4.7 (protocol 51)
   without JVM/PojavLauncher; keep the existing control layout.
5. **The Witcher** — a full port to iOS 10 and Android 4.1+, with Russian
   UI/voice only and a 500–600 MB size budget.

The detailed task list is in [task.md](task.md). It is mirrored in
`AlexiusBuilder10/task.md`.

## Layout

```
iCraft10/
├── task.md                  # main task list
├── prototype/ios/           # existing iOS 10 touch UI prototype
│   ├── main.m
│   ├── Info.plist
│   ├── entitlements.plist
│   └── README.md
├── .gitignore
└── LICENSE                  # GPL-3.0
```

## Build

The prototype is built with AlexiusBuilder10:

```bash
cd /path/to/iCraft10/prototype/ios
python3 /path/to/AlexiusBuilder10/linuxios.py build --project .
```

The output is `prototype/ios/build/iCraft10.ipa`. Install it on a
jailbroken iPad mini 2 with the usual IPA installer/AppSync setup.

Android builds will use the Android backend described in `task.md`; until
then, the iOS prototype is the reference implementation of the touch UI.

## Rules

- No game assets, Minecraft jars, Witcher data, keys, tokens, keystores or
  built IPAs/APKs in git. See `.gitignore`.
- The user supplies their own legal game copies. The Witcher port starts
  only after the user provides a GOG copy; it is never distributed.
- Keep the repository private.

## License

GPL-3.0. See [LICENSE](LICENSE).
