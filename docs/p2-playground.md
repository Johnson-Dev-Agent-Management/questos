# P2 Quest 2 calibration

## Select, sign and install on Windows

Use the Windows artifact `quest2-p2-windows-2022` from a specific passing merged
run. Extract it into a fresh folder and keep the signed P1 APK in its original
folder. Compare the unsigned APK hash with that run's Windows export log and
`build-manifest.json`. The P2 package is `org.johnsondev.questos.dev`,
code **4**, name **0.2.1-p2**, arm64, min SDK 29 / target 32.
The launcher label is **QuestOS P2**. The added permission is
`com.oculus.permission.HAND_TRACKING`; the feature
`oculus.software.handtracking` is optional. Both OpenXR permissions remain.

Use the trusted tools and existing development key from the
[P1 Windows handoff](p1-headset-handoff.md#install-the-owner-tools-once-windows-x64).
From the new folder, inspect, align and sign locally. Enter the expected hash
from the selected P2 run at the prompt. Keep the signed hash, certificate and
source/run identity with the private hardware record.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $tools = "$env:LOCALAPPDATA\QuestOS\OwnerTools"
    $env:JAVA_HOME = "$tools\java\jdk-17.0.21+9"
    $bt = "$tools\build-tools\android-16"
    $key = "$env:LOCALAPPDATA\QuestOS\Keys\questos-dev.p12"
    $apk = '.\questos-p2-unsigned.apk'
    $aligned = '.\questos-p2-aligned.apk'
    $signed = '.\questos-p2-signed.apk'
    $expected = (Read-Host 'P2 unsigned APK SHA-256 from the selected CI job').Trim()
    if ((Get-FileHash $apk -Algorithm SHA256).Hash -ne $expected) { throw 'Unexpected APK' }
    & "$bt\aapt2.exe" dump badging $apk
    if ($LASTEXITCODE -ne 0) { throw 'Package inspection failed' }
    & "$bt\aapt2.exe" dump xmltree $apk --file AndroidManifest.xml
    if ($LASTEXITCODE -ne 0) { throw 'Manifest inspection failed' }
    if ((Read-Host 'Checked P2 identity, XR metadata and permissions? Type yes') -ne 'yes') { return }
    & "$bt\zipalign.exe" -P 16 -f 4 $apk $aligned
    if ($LASTEXITCODE -ne 0) { throw 'Alignment failed' }
    & "$bt\zipalign.exe" -c -P 16 4 $aligned
    if ($LASTEXITCODE -ne 0) { throw 'Alignment verification failed' }
    & "$bt\apksigner.bat" sign --ks $key --ks-key-alias questos-dev --out $signed $aligned
    if ($LASTEXITCODE -ne 0) { throw 'Signing failed' }
    & "$bt\apksigner.bat" verify --verbose --print-certs $signed
    if ($LASTEXITCODE -ne 0) { throw 'Signature verification failed' }
    Get-FileHash $apk, $aligned, $signed -Algorithm SHA256
}
```

After verification, update the development package on the intended headset
with the same certificate, over local authorized USB:

```powershell
$adb = "$env:LOCALAPPDATA\QuestOS\OwnerTools\platform-tools\platform-tools\adb.exe"
& $adb -d install -r .\questos-p2-signed.apk
```

## Standalone trial

1. Disconnect USB. With hand tracking enabled, leave the controllers down and
   open QuestOS P2 from Unknown Sources. Hold up each hand, spread the fingers
   and pinch. Check that the palm and fingers follow your pose and the beam
   still selects the cube. Move one hand out of view and bring it back open.
   Check that its model disappears and recovers without a stray selection.
   Pick up a Touch controller and try the same targets. Check Exit with a
   pinch, the Touch B/Y button on relaunch, and the system menu.
2. Face the cube and the eight colored sculptures on plinths. **Sample A**
   uses a coarse mesh (16 radial segments, 8 rings). **Sample B** uses a
   fine mesh (96 segments, 64 rings) for the same eight sculptures.
   Each preset settles for **3 seconds** and records **15 seconds**.
   The fine mesh is released on return to A. Stop or Baseline cancels
   immediately. Opening the system menu or pausing interrupts the window.
   A 20-second wall-clock limit bounds each trial on the next responsive
   callback. Stop if uncomfortable.
3. With meters on, the panel shows the current mesh detail and a recent app
   callback gap twice per second. After a window, the result keeps its A or B
   label while the scene returns to coarse detail. Select **Save sample**
   before starting another run to keep the completed window locally.

## What to measure

| Quantity | Source, units and limits |
| --- | --- |
| App callback gap | Monotonic microseconds between consecutive focused Godot `_process` entries after settling. The display uses ms, nearest-rank p95/p99, maximum, and the count strictly over 20 ms. That count is a calibration reference, not a pass threshold. Long intervals stay in the data. A late first callback shortens no window: a run must span 15 s or report incomplete. Saturation at 16,384 gaps and timeout invalidate the window. |
| Renderer buffer usage | Godot `RenderingServer.RENDERING_INFO_BUFFER_MEM_USED`, sampled about every 0.5 s, in bytes. Compatibility tracks GL buffer allocations minus frees across the renderer. This limited memory measure includes UI buffers; it does not measure total process memory, physical GPU residency or execution time. A zero/unavailable reading makes the range unavailable. Validate scope, variation and response on the actual release APK before relying on it. |
| Mesh detail | Segment and ring counts describe the workload. Callback pacing and counts cannot establish CPU/GPU execution cost, display refresh, frame delivery or GPU headroom. |

[Godot 4.6.3 Compatibility counter](https://github.com/godotengine/godot/blob/4.6.3-stable/drivers/gles3/storage/utilities.cpp#L434)
and [buffer allocation accounting](https://github.com/godotengine/godot/blob/4.6.3-stable/drivers/gles3/storage/utilities.h#L83).
The action map retains Touch and offers EXT hand aim/pinch and the simple
controller aim/select fallback for runtimes emulating that profile. It needs no
new native dependency. The owner confirmed aiming and pinching on the previous
0.2.0-p2 build and reported no clear performance difference with extra cubes.
The gallery draws a small joint-driven hand model for each tracked hand.
Check its alignment and tracking loss on this APK. [Godot hand interaction profiles](https://docs.godotengine.org/en/4.6/tutorials/xr/openxr_hand_tracking.html).

## Record and compare

Start by comparing the renderer buffer ranges for A and B, then check that the
range returns toward A after B. Similar callback times are a valid observation.
Keep the old cube-count records separate from this gallery comparison.

Warm up at baseline for about two minutes. Keep the same signed build, input
mode, gaze direction, renderer settings, power state and instrumentation for
both conditions. Collect three 15 s windows per condition, for example A/B,
B/A, A/B. Record window order, interruptions, refresh if available, and
thermal/comfort observations. Retain invalid runs as such and note their cause.
Outside a window, Meters toggles the readout and sampling together. Repeat the
same preset with meters off to inspect observer effects using an independent
source if available; without one the total overhead is unquantified.

Save sample writes a numbered JSON file only when selected, with up to 32
slots and no overwrite. Schema 2 records the workload, vessel count, radial
segments, rings, preset, renderer, target and observed duration,
chronological callback gaps (µs), and buffer samples as pairs of time offset
(µs since the end of settling) and bytes (null if unavailable). The first
callback offset plus successive gaps reconstructs the timing series. On an
owner-authorized USB connection after testing, copy files to an owner-only
folder, e.g. for the first slot:

```powershell
& $adb -d pull /sdcard/Android/data/org.johnsondev.questos.dev/files/Documents/questos-p2-01.json .
```

Record exact signed hash, commit, toolchain/firmware profile, input mode and
conditions alongside these files. If copying is unavailable, transcribe the
panel result. Preserve the per-window percentiles, maximum, long-gap count,
sample counts and buffer range. Compare within-condition variation with the
A/B differences and look for a return toward baseline. Calibrate first, then
agree on limits, exclusion/repeat rules and a comparison metric before
collecting **fresh** acceptance windows. P2 needs a repeatable measured
resource, execution-time or frame-delivery response beyond variation.
Mark an unavailable or inconclusive result explicitly. See the
[measurement plan](QuestOS_Technical_Plan_v0.4.md#5-measurements-and-acceptance).
