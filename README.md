<div align="center">
  <img src="ipad/Icon167.png" width="80" alt="">
  <h1>GloveLink</h1>
  <p>Half-Life: Alyx on iPad Pro and Quest 3 over a single USB-C cable.</p>
  <p><a href="#first-session">First session</a> · <a href="docs/build.md">Build</a> · <a href="docs/stream.md">Streaming</a> · <a href="CHANGELOG.md">Changelog</a> · <a href="#credits">Credits</a></p>
</div>

GloveLink runs the game on an iPad. A Quest 3 sends head and controller poses over USB Ethernet and receives stereo video in return. The iPad can show a live view from the left eye. A Mac prepares the build and can stay disconnected during play.

**0.10 · Experimental.** The opening balcony, locomotion, Touch controls and spectator view worked on an M5 iPad Pro with 12 GB of memory and a Quest 3 in 0.6.2. The 0.9 refresh-rate logic passed software tests. Physical display switching, sustained 90 or 120 FPS and a full playthrough remain unverified.

## First session

1. Install [matching builds](docs/build.md). Sign in to Steam with an account that owns Alyx, download the game on the iPad and verify the files.
2. [Configure USB Ethernet](docs/prototypes.md#usb-ethernet), connect a USB-C data cable and open GloveLink on Quest.
3. On the iPad, open the USB launch panel and run the USB test. Check the received bitrate and packet loss.
4. Start with **Balanced**, **Auto** refresh and the regular game menu. Put on the headset so the client can send poses. Choose **First map** to go straight to the balcony.

Keep the same signing team and bundle identifier when updating. Deleting the iPad app also deletes its local game files and saves. Steam Cloud sync is disabled.

## Source

| Area | Entry points |
|---|---|
| iPadOS | [Library](ipad/App.swift) · [Game launch](ipad/Bridge.m) · [Spectator view](ipad/Mirror.swift) |
| Streaming | [OpenVR bridge](ipad/Remote.inc) · [Metal](ipad/eyes.txt) · [VideoToolbox and UDP](ipad/Link.m) |
| Quest | [OpenXR and Touch](quest/link.c) · [MediaCodec](quest/Main.java) · [Refresh policy](quest/Rate.h) |
| Archive | [USB, Wi-Fi and diagnostics](docs/prototypes.md) |

## Credits

Built on [Glovebox](https://github.com/glovebox-vr/glovebox) by [glovebox-vr](https://github.com/glovebox-vr) and [Klepton](https://github.com/shinyquagsire23/Klepton) by [Max Thomas](https://github.com/shinyquagsire23). See [Third-party notices](THIRD_PARTY_NOTICES.md) for licenses and additional credits.

## License

[MIT](LICENSE) for GloveLink code. Each player needs their own Steam copy of Half-Life: Alyx. Game files and personal builds stay on the player's devices. [License and game files](docs/LEGAL.md)
