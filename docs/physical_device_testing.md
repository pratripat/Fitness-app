# FitTrack AI — Real-Camera Testing on a Physical Phone

This is the runbook for the real-camera pose validation (validation pass task 3).
The emulator can only feed synthetic pose sequences; only a physical phone with a
real camera exercises the MLKit pose pipeline and the rule-engine thresholds
against actual reps, lighting, occlusion, and frame drops.

## 1. Connect the phone (10 minutes)

Any modern Android phone works. You do NOT need to root it or unlock the
bootloader.

1. On the phone: **Settings → About phone** → tap **Build number** 7 times.
   This enables **Developer options**.
2. **Settings → Developer options** → enable **USB debugging**.
3. Connect the phone to the laptop with a **USB cable** (data cable, not a
   charge-only one). The phone will show a dialog **"Allow USB debugging?"** —
   tick "Always allow from this computer" and accept.
4. On the laptop, verify the phone is visible:

   ```bash
   adb devices
   ```

   Expected output (not "unauthorized"):

   ```
   List of devices attached
   <serial>   device
   ```

   If it says `unauthorized`, unplug/replug and accept the dialog again. If the
   phone is not listed at all, try a different USB port/cable.

5. Optional (if you dislike cables): after the USB pairing above, run
   `adb tcpip 5555` then `adb connect <phone-ip>:5555` and unplug. USB is simpler.

## 2. Make the backend reachable from the phone

The phone cannot use `10.0.2.2` (that alias only exists inside the Android
emulator). The app must point at your laptop's LAN IP:

- Laptop LAN IP (as seen by the phone): `192.168.159.225` (verify with `hostname -I`).
- The backend must be running on the laptop:
  ```bash
  cd backend && npm run dev   # or however you normally start it
  ```
- The backend already listens on all interfaces (`app.listen(PORT)`), so no code
  change is needed. Both devices must be on the same Wi-Fi/network.
- Sanity check from the phone: open `http://192.168.159.225:4000/api/health` in the
  phone's browser → expect `{"status":"ok",...}`.

## 3. Build the app pointing at the laptop

```bash
cd frontend
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.159.225:4000
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

(Replace the IP with your laptop's current LAN IP.) The app's cleartext-HTTP flag
is already enabled in the manifest, so plain `http://` works.

## 4. Pose-validation protocol (task 3)

Goal: run the live form coach through **3 sets per exercise for all 6 supported
lifts**, mixing deliberately good and deliberately bad reps, and record what the
rule engine reports vs. what actually happened.

Supported exercises: `squat`, `deadlift`, `bench_press`, `overhead_press`,
`barbell_row`, `bicep_curl`.

For each exercise, per set:
- Do ~5 reps, with a known mix, e.g. 2 good, 1 deliberately bad, 2 good.
- Deliberate bad patterns to try (these map to the rule-engine deviations):

  | Exercise        | Deliberate bad rep                          | Expected deviation           |
  |-----------------|---------------------------------------------|------------------------------|
  | squat           | shallow (half) squat                        | `not_deep_enough`            |
  | squat           | knees pushed far forward                    | `knees_too_far_forward`      |
  | squat           | chest collapsing forward                    | `torso_lean_forward`         |
  | deadlift        | rounded lower back                          | `lower_back_rounding`        |
  | deadlift        | hips shoot up first                         | `hips_rise_fast`             |
  | bench_press     | shallow half rep                            | `partial_range_of_motion`    |
  | bench_press     | wrist bent back under bar                   | `wrist_drift`                |
  | overhead_press  | leaning back (arching)                      | `back_arch`                  |
  | overhead_press  | not locking out at the top                  | `incomplete_lockout`         |
  | barbell_row     | standing too upright (no hinge)             | `torso_drift_upright`        |
  | bicep_curl      | swinging the weight with momentum           | `swinging`                   |
  | bicep_curl      | elbow floating away from the body           | `elbow_flare` / `incomplete_flexion` |

- Record per set:
  - **rep count** the app reports vs. reps actually performed (count accuracy),
  - **false positives** (app flagged `bad`/`warning` on a rep that was fine),
  - **false negatives** (app called a genuinely bad rep `good`),
  - **tracking failures**: camera loses the skeleton mid-set (occlusion, bad
    lighting, moving too fast) → count frames where no pose was produced.

Log format (one line per set):

```
squat set1: did=5 counted=4 FP=1 FN=1 dropouts=2 (lighting: dim)
```

Run it 3 sets per exercise. If a clearly-wrong threshold shows up (e.g., every
rep flagged bad, or bad reps never caught), change the threshold in
`frontend/lib/services/pose/rule_engine.dart`, rebuild, and re-run that exercise —
recording before/after values in `docs/decisions.md`.

## 5. Known limits to report honestly

- The rule engine uses 2D joint angles from a side-ish camera view; MLKit on a
  front camera (selfie) is less reliable for these measurements.
- `shinLean`, `wristDrift`, `shoulderElevation` are derived/approximated metrics —
  their absolute values may not match what a physio would measure.
- Thresholds are kinesiology-reference heuristics, not tuned on real capture yet.
