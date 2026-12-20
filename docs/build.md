# Build GloveLink 0.10

[GloveLink](../README.md) / Apple silicon Mac

Run commands from the repository root. Quest builds go to `dist/`. Personal iPad builds go to `local-only/`. The refresh policy tests require only a C compiler and Bash.

```sh
bash build.sh test
```

## Quest 3

Place these folders or symlinks under `quest/`.

| Path | Dependency |
|---|---|
| `android-15` | Android Build Tools 35.0.0 |
| `android-35` | SDK Platform 35 with android.jar |
| `android-ndk-r27c` | Android NDK r27c |
| `xr` | Extracted [OpenXR Loader 1.1.54 AAR](https://repo.maven.apache.org/maven2/org/khronos/openxr/openxr_loader_for_android/1.1.54/openxr_loader_for_android-1.1.54.aar) |

Install a JDK, zip and Android Platform Tools. Reuse the original `quest/debug.jks` to update an existing client. The build script generates a local debug key if the file is missing.

```sh
bash build.sh quest
adb -d install -r dist/GloveLink-Quest-USB-0.10.2.apk
```

## iPad

The IPA build requires a prepared local runtime. A fresh clone alone cannot produce a working game package. The development setup uses Xcode 27.3 and an iPadOS 18.0 deployment target.

1. Place [Glovebox](https://github.com/glovebox-vr/glovebox/tree/521e6a68d496768624c4fff17ba3be7d738fc7ef) in `glovebox/` and extract [MoltenVK](https://github.com/KhronosGroup/MoltenVK/releases/tag/v1.4.2) so that `MoltenVK/MoltenVK/include` exists.
2. Prepare iOS arm64 builds of Klepton and klalyx under `glovebox/klepton/build/ipad`, LuaJIT under `glovebox/src/LuaJIT/src`, and SteamLauncherKit with CSteamSupport at the paths in [flags.sh](../ipad/flags.sh). The target requires iOS libraries.
3. Populate `ipad/Payload/GloveLink.app` from your local build. Its `Frameworks` directory must contain the converted game modules, runtime libraries, MoltenVK, SDL2 and SDL3. Add `sysroot`, `alyx-demo` and `alyx.foz` to the app root. Preparing these components is a separate local step.
4. Run the build, then sign the IPA and its embedded frameworks with your provisioning profile. Keep the bundle ID `dev.glovelink.alyx` when updating an existing installation.

```sh
bash build.sh ipad
```

The script verifies a temporary signed copy. The output `local-only/GloveLink-iPad-0.10.1-unsigned.ipa` still needs your signature. Keep the package private alongside your game files.

## Source releases

Run `bash build.sh source` from a reviewed commit. The command checks the committed tree against `tools/source-files.txt` and writes a source ZIP under `release/`. Review the contents before publication. Update the list manually when adding or removing source files. Never upload the working directory, local builds or game data. See [distribution policy](LEGAL.md).
