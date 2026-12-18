# iCraft10 iOS prototype

This is the existing iOS 10 touch-control prototype for iCraft10 (Pojav).
It contains the touch layout and input UI that must be kept and optimized:

- left virtual joystick;
- right swipe-look area;
- attack, place/use, jump, sneak and inventory buttons;
- Xbox/MFi controller handling.

## Status

The prototype is a UI/control reference, not a working game launcher yet.
Several actions currently only log events, and `initJvmSession` does not load
a full JVM/game stack. The task is to wire the existing controls to the real
game, fix crashes and optimize, not to redesign the touch layout.

See [../../task.md](../../task.md) for the work plan.

## Build

Build with [AlexiusBuilder10](https://github.com/KaDZuto/AlexiusBuilder10):

```bash
cd /path/to/iCraft10/prototype/ios
python3 /path/to/AlexiusBuilder10/linuxios.py build --project .
```

The builder compiles `main.m`, packages `Info.plist`/`PkgInfo`, signs with
`ldid` and produces `build/iCraft10.ipa`.

Jailbreak entitlements for local testing are in `entitlements.plist`.
Do not commit built IPAs, game files, keys or tokens.
