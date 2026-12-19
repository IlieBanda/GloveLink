# Prototype archive

[GloveLink](../README.md) / Early transport tests

The original clients stream a synthetic Metal scene. The headset sends eye and controller poses to the iPad, which encodes stereo video with VideoToolbox and sends it over UDP.

| Directory | Purpose |
|---|---|
| [usb](../usb) | Direct USB-C connection over CDC-NCM, version 0.2 |
| [wifi](../wifi) | Manual IPv4 setup, version 0.1 |
| [diagnostics](../diagnostics) | Metal, Vulkan, HEVC, H.264 and memory tests |

## USB Ethernet

Tested with Quest 3 v206 and iPad Pro M5 on iPadOS 27. These commands change the Quest USB mode and configure usb0. Wait for ADB to reconnect after the first command.

```sh
adb shell svc usb setFunctions ncm
adb wait-for-device
adb shell cmd ethernet set-ip-configuration usb0 static 169.254.77.2/16
adb shell svc usb setScreenUnlockedFunctions ncm
```

Connect a USB-C data cable. Wait for an iPad Ethernet address in 169.254.x.x or set 169.254.77.1 with subnet mask 255.255.0.0 and no gateway. Open the Quest client first, then the iPad host. Allow local network access. The unencrypted stream uses UDP port 48480 on a trusted direct link. Wi-Fi is optional.

To restore DHCP and the default USB mode on the test setup, run the following over ADB.

```sh
adb shell cmd ethernet set-ip-configuration usb0 dhcp
adb shell svc usb setScreenUnlockedFunctions
adb shell svc usb setFunctions
```

## Building the prototypes

Use Xcode with the iPhoneOS SDK, Python 3 and zip. Sign the IPA in `dist/` with your own profile.

```sh
bash build.sh usb
bash build.sh wifi
bash build.sh diagnostics
bash build.sh usb quest
bash build.sh wifi quest
```

For diagnostics, extract [MoltenVK iOS 1.4.2](https://github.com/KhronosGroup/MoltenVK/releases/tag/v1.4.2) under `diagnostics/` so that `diagnostics/MoltenVK/MoltenVK/include` exists. The build writes memory entitlements to `dist/Memory.entitlements`.

For Android, use the [Quest dependencies](build.md#quest-3) under `usb/` or `wifi/`. Both clients share a package ID. Keep the same signing key for updates.
