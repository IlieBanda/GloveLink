# Stream settings

[GloveLink](../README.md) / USB

| Preset | Per eye | FPS | Target Mbps |
|---|---:|---:|---:|
| Economy | 1024 × 1024 | 45 | 15 |
| Balanced | 1280 × 1280 | 60 | 50 |
| 90 FPS | 1280 × 1280 | 90 | 80 |
| Experimental HEVC | 1600 × 1600 | 90 | 150 |

Start with **Balanced**. Repeat the same route with a smooth head turn and a snap turn. Change one setting at a time. The sliders reach 300 Mbps for HEVC and 500 Mbps for H.264. Sustainable throughput depends on the scene, cable and decoder.

## Reading the overlay

- **Game** counts stereo pairs submitted by OpenVR.
- **Video** counts fresh video textures on Quest. At 45 FPS on a 90 Hz display, the headset may use one frame twice.
- **Hz** comes from OpenXR. A dash means the headset has yet to confirm a current reading.
- **Mbps** measures encoded data over the latest interval. A simple scene can use much less than the target.
- **ms** in the mirror measures decoder latency. The pose-to-texture report covers the interval from sending a pose to updating the texture, excluding final composition and display scanout.

Auto prefers a matching refresh rate, then double the stream rate, then the nearest higher supported rate. If all available rates are lower, it picks the highest. The report flags unsupported manual choices.

### Head motion and frame delivery

Quest 0.10.2 checks the decoder surface on every XR tick. Only a new texture timestamp with a matching pose counts toward video FPS. Compare the counters over the same interval with the headset awake.

```sh
adb -d logcat -s GLINK:I
```

- **USB RX** counts complete frames per second before decoding. **TEXTURE** counts fresh frames per second after decoding.
- **repeatsTotal** counts live XR ticks that reused the last frame. A 60 FPS stream on a 120 Hz display normally repeats each frame once.
- **unmatchedTotal** counts new texture timestamps missing from pose history. Check this first if the image disappears on a turn.

A local Mac test with Quest 0.10 reached 120 Hz while delivering 36 fresh textures per second in one interval. Median pose-to-texture time was 58 ms and p95 was 67 ms. These measurements predate the 0.10.2 change. Its effect on perceived lag still needs a headset test.

## Troubleshooting

| Symptom | Check |
|---|---|
| Waiting for poses | Bring GloveLink to the foreground on Quest and check that iPad Ethernet has a 169.254.x.x address. |
| Freezes on snap turns | Enable adaptive bitrate. Check incomplete frames and UDP errors. The USB test measures transport without decoding. |
| Colors differ from the mirror | Compare sRGB and the legacy 0.5 mode in the same scene. |
| Game exits | Open the Alyx launch log. Fully restart the app after a library probe or game session before trying again. |

## 0.10 · Head rotation tests

Use Quest 0.10.2 with iPad 0.10.1. Compare these modes at the same resolution, bitrate and codec. Start at 1280 per eye and 80 Mbps HEVC. Check the acknowledged display rate before judging smoothness.

| Mode | Video target | Requested display | Rotation |
|---|---:|---:|---|
| OpenXR | User selection up to 120 FPS | Auto or manual, 120 Hz at 120 FPS | Runtime compositor |
| 45 → 90 | 45 FPS | 90 Hz | Late eye rotation on Quest |
| 60 → 120 | 60 FPS | 120 Hz | Late eye rotation on Quest |

The extra pass samples the decoded image at the relative orientation between its source pose and a late OpenXR view for the predicted display time. The projection layer uses the corrected orientation so the runtime can handle the remaining motion. Each eye samples its own half of the stereo frame. Missing edge pixels fade to black. There is no depth, optical flow, translation correction or interpolation of moving objects. A snap turn commanded by a stick needs a new game frame.

Start with zero additional prediction. Compare +10 ms and +20 ms with slow head turns and abrupt stops. Reduce it if the image overshoots. The headset can reject a future locate request and fall back to normal tracking. The protocol acknowledges the configured lead. Acknowledgment alone does not measure pose accuracy.

Compare 30 seconds in the same scene. Save the report after each run. Record pose-to-texture p50/p95, decode p95, fresh video FPS, display Hz, superseded pairs and packet loss. Pose-to-texture excludes the local warp and scanout. Compare perceived rotational stability separately.

### Implementation references

- [ALVR a9abb6c](https://github.com/alvr-org/ALVR/blob/a9abb6c/alvr/client_openxr/src/stream.rs) separates render and display views and bounds decoder waiting.
- [WiVRn 06ff289](https://github.com/WiVRn/WiVRn/blob/06ff289/client/scenes/stream.cpp) associates poses and display feedback with decoded frames. Its [tracking loop](https://github.com/WiVRn/WiVRn/blob/06ff289/client/scenes/stream_tracking.cpp) samples predicted poses.
- [Glovebox 521e6a6](https://github.com/glovebox-vr/glovebox/blob/521e6a6/klepton/visionos/Sources/KleptonCompositor.swift) separates application reprojection from final system correction on visionOS.

GloveLink keeps its own USB protocol and OpenGL ES client. Neither ALVR nor WiVRn is a build dependency.
