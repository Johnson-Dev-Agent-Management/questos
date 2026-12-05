# P2 Quest 2 calibration

## Select, sign and install on Windows

Use the Windows artifact `quest2-p2-windows-2022` from a specific passing merged
run. Extract it into a fresh folder and keep the signed P1 APK in its original
folder. Compare the unsigned APK hash with that run's Windows export log and
`build-manifest.json`. The P2 package is `org.johnsondev.questos.dev`,
code **5**, name **0.2.2-p2**, arm64, min SDK 29 / target 32.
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

1. Disconnect USB and open QuestOS P2 from Unknown Sources with hands enabled.
   In the clearing, look ahead at the mountain, down at the trail sign, and
   around at the trees. Check the sign from your normal seated or standing
   position. Point and pinch **Preview Low** and **Preview High**. Watch the
   nearby boulder edges and pine crowns. Each preview holds indefinitely.
2. From either preview, pinch **Run comparison** once. Watch Low settle for
   3 s and record for 15 s, then High do the same automatically. The sign
   shows the phase and countdown. After about 36 s, the scene returns to Low
   and shows both readings alongside High minus Low. Pinch **Save comparison**
   before the next run if you want to keep this pair.
3. Try **Stop** during each half. Open the system menu during High and resume.
   Each interruption should return to Low without offering a partial result.
   A 20 s deadline per phase also cancels the pair on the next responsive
   callback. Stop for discomfort. Check the hands through tracking loss,
   Touch fallback, Exit, and B/Y on a controller.

## What the pair measures

The two previews and the benchmark use the same mesh switch. Six nearby pines
and five boulders change geometry. Instance transforms, materials, terrain,
distant trees, lighting and the stationary viewpoint stay fixed. The exporter
bundles all models. [Assets and mesh sources](clearing-assets.md).

| Reading | Definition |
| --- | --- |
| Peak buffers (KiB) | Maximum renderer buffer allocation reported by Godot Compatibility, sampled about twice per second. The saved unit is bytes (1024 B per KiB). Includes UI buffers. Any unavailable or zero reading leaves that level and its difference unavailable. |
| App p95 (ms) | Nearest-rank 95th percentile of monotonic time between focused Godot process callbacks. |
| Worst gap (ms) | Maximum callback interval, including long gaps. |
| Gaps over 20 ms | Count of intervals strictly greater than 20,000 µs. This is a calibration reference. |

Read differences as **High minus Low**. Buffer allocation and callback gaps
alone cannot establish GPU execution time, displayed frames, or headroom.
The recorder retains p99, all callback gaps, and time-offset buffer readings.
Both windows must span 15 seconds after their first sampled callback and fit
the 16,384-gap capacity and elapsed deadline. Partial pairs are discarded.
[Godot buffer accounting](https://github.com/godotengine/godot/blob/4.6.3-stable/drivers/gles3/storage/utilities.h#L83).

## Record and compare

Warm up at Low for about two minutes. Keep the same signed build, gaze
direction, hand/controller mode and comparable power conditions. Run **three
complete pairs**. Compare the Low results across repeats, then the High
results, then the three differences. Every pair runs Low first, so order and
thermal drift can influence the result. A **Meters off** rehearsal runs the
same phases with sampling disabled. An independent source would be needed to
estimate total observer overhead.

Save writes one schema-3 JSON file per pair to a free numbered slot (01–32).
Both ordered windows include actual duration, first callback offset, all
callback gaps (µs), buffer samples (µs since settling ended, bytes or null),
and metrics. The pair also identifies the build version, workload, renderer,
settle interval and target duration. Existing cube and gallery records retain
their original names. To retrieve one pair over local authorized USB:

```powershell
& $adb -d pull /sdcard/Android/data/org.johnsondev.questos.dev/files/Documents/questos-pair-01.json .
```

Keep the signed hash, commit, device/firmware profile, run order and conditions
with your private hardware record. If a reading is unavailable, or the
difference falls within run-to-run variation, record that outcome. Freeze
owner-approved criteria before collecting fresh acceptance pairs.
[Measurement and acceptance plan](QuestOS_Technical_Plan_v0.4.md#5-measurements-and-acceptance).
