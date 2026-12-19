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

## Troubleshooting

| Symptom | Check |
|---|---|
| Waiting for poses | Bring GloveLink to the foreground on Quest and check that iPad Ethernet has a 169.254.x.x address. |
| Freezes on snap turns | Enable adaptive bitrate. Check incomplete frames and UDP errors. The USB test measures transport without decoding. |
| Colors differ from the mirror | Compare sRGB and the legacy 0.5 mode in the same scene. |
| Game exits | Open the Alyx launch log. Fully restart the app after a library probe or game session before trying again. |
