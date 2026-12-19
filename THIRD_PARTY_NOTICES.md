# Third-party notices

## Glovebox

**[Glovebox](https://github.com/glovebox-vr/glovebox) · [glovebox-vr](https://github.com/glovebox-vr) · [MIT](licenses/Glovebox.txt)**<br>
Copyright (c) 2026 the Glovebox contributors

GloveLink adapts the Glovebox launcher model, SteamLauncherKit integration, game setup and OpenVR platform code for iPadOS. The Quest client, USB transport, streaming pipeline and spectator view are GloveLink components.

The integration uses [Glovebox 0.1.5, revision 521e6a6](https://github.com/glovebox-vr/glovebox/tree/521e6a68d496768624c4fff17ba3be7d738fc7ef). The [upstream notices](licenses/Glovebox-notices.md) describe Glovebox's own distribution, including components specific to its Mac installer.

## Klepton

**[Klepton](https://github.com/shinyquagsire23/Klepton) · [Max Thomas](https://github.com/shinyquagsire23) · [MIT](licenses/Klepton.txt)**<br>
Copyright (c) 2026 Max Thomas

GloveLink uses the [Klepton tree maintained in Glovebox](https://github.com/glovebox-vr/glovebox/tree/521e6a68d496768624c4fff17ba3be7d738fc7ef/klepton) for ARM64 loading, runtime compatibility and the Alyx integration. The OpenVR platform adapter in this repository is modified for remote tracking and stereo output.

## Components and acknowledgments

The links below point to local license texts. Some components enter the build through the locally prepared runtime.

| Component | Contribution | License or notice |
|---|---|---|
| Khronos Group · OpenXR Loader for Android 1.1.54 | Quest runtime interface | [Apache 2.0](licenses/OpenXR-Loader.txt) |
| Khronos Group · MoltenVK | Vulkan over Metal | [Apache 2.0](licenses/Apache-2.0.txt) |
| Valve · OpenVR SDK | Headers and API definitions | [BSD 3-Clause](licenses/OpenVR.txt) |
| Valve · SteamVR Unity Plugin | Skeleton hand poses | [BSD 3-Clause](licenses/SteamVR-Unity-Plugin.txt) |
| Valve · GameNetworkingSockets | Headers | [BSD 3-Clause](licenses/GameNetworkingSockets.txt) |
| Valve · Fossilize | Vulkan pipeline replay | [MIT](licenses/Fossilize.txt) |
| Valve · Steam Audio | Default HRTF, CIPIC subject 124 | [Apache 2.0](licenses/Apache-2.0.txt) |
| SDL contributors | Platform services and SDL 2 compatibility | [SDL 3](licenses/SDL3.txt) · [sdl2-compat](licenses/sdl2-compat.txt) |
| Mike Pall and LuaJIT contributors | Lua runtime | [LuaJIT](licenses/LuaJIT.txt) |
| Meta · Zstandard | Steam content decompression | [BSD 3-Clause](licenses/zstd.txt) |
| Igor Pavlov · LZMA SDK | Steam content decompression | [Public domain](licenses/LZMA-SDK.txt) |
| DejaVu Sans | Upstream runtime menu font | [Font notices](licenses/DejaVu-Sans.txt) |

## Debian ARM64 runtime

The [pinned package manifest](https://github.com/glovebox-vr/glovebox/blob/521e6a68d496768624c4fff17ba3be7d738fc7ef/packages/alyx/runtime-debs.json) identifies the packages and hashes. [Debian copyright records](licenses/debian) retain package-specific terms. The [GCC 14 record](licenses/debian/gcc-14-base.txt) covers libatomic1, libgcc-s1 and libstdc++6. Check the applicable source distribution and relinking requirements before distributing any runtime binaries.

## Game content and identity

Half-Life: Alyx, Source 2 and Steam belong to Valve. Each player needs their own Steam copy. Keep game data, converted game libraries and shader caches out of public releases. GloveLink is independent of Glovebox, Klepton, Valve, Apple and Meta. No endorsement is implied.
