# Steps

A free step counter and walking companion for Android and iPhone. No ads, no
account, no subscription: the features that pedometer apps usually charge for are
simply included.

## Features

- **Step counting** from the phone's own low-power sensor, with distance,
  calories, active time and an hourly chart
- **Reports** by day, week, month and year, plus records and personal insights
- **Goals** with streaks, and a suggested goal based on your last two weeks
- **Workouts**: walk, run, hike or cycle with a GPS route, pace, climb, time per
  kilometre and automatic pausing, or indoors without GPS
- **Interval coach** that tells you when to speed up and slow down
- **Virtual journeys**: walk the Camino or around the Moon with everyday steps
- **Achievements**, **water** and **weight** with BMI and trend
- **Reminders** for walking and drinking water
- **Backup and restore**, and CSV export
- Light, dark and pure black themes in six colours; metric or imperial units

### Differences between the platforms

| | Android | iPhone |
|---|---|---|
| How steps are counted | Hardware step counter, read by a background service | Core Motion |
| Steps from before installing | No | Up to the last 7 days |
| Live notification, goal alert, home-screen widget | Yes | No |
| Pause counting | Yes | No |
| Interval coach without GPS | Yes | No, iOS suspends the app |

Not included: sync with Health Connect, Samsung Health or Apple Health, and a
smartwatch app.

## Requirements

- Android 7.0 or later, on a phone with a step counter sensor
- iPhone: see `IPHONEOS_DEPLOYMENT_TARGET` in the Xcode project

## Build and run

Install [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4 or later,
then:

```sh
flutter pub get
flutter test
flutter run            # on a connected phone
flutter build apk --release --target-platform android-arm64
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. Release
builds are signed with your local debug key unless `android/key.properties`
exists. Android only installs an update that has the same signature, so keep
using the same key, and back up from the app before changing it.

### iPhone

Building for iPhone needs a Mac with Xcode. Open `ios/Runner.xcworkspace`, choose
your team under *Signing & Capabilities*, and run. Without a Mac, each CI run
attaches an unsigned `.ipa`, which has to be signed with an Apple ID before it can
be installed. Apps signed with a free Apple ID stop opening after 7 days and need
signing again.

### If Android stops counting

Some manufacturers, OnePlus and Samsung among them, close background apps
aggressively. Accept the battery prompt on the Today screen. On OnePlus also allow
*Auto launch* for the app; on Samsung add it to *Never sleeping apps*. If the
service is closed anyway, the sensor keeps counting and the app catches up when
you open it, as long as the phone was not restarted in between.

## Privacy

Everything is stored on the phone. Map images come from OpenStreetMap, which
therefore sees the area you view when a route is on screen. On Android, the
system's own backup may include the app's data if you have it switched on.

## How it fits together

- `lib/logic`: calculations with no UI or platform code
- `lib/data`: models and the SQLite database
- `lib/services`: sensor bridge, workout recording, reminders, backup
- `lib/ui`: screens and widgets
- `android/app/src/main/kotlin`: step service, widget, sensor storage
- `ios/Runner/AppDelegate.swift`: Core Motion bridge

Distance is steps × step length (41.4% of height unless you measure it). Calories
are the energy used by moving, from the ACSM walking and running equations. Both
are estimates, not medical measurements.
