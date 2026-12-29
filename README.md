# Steps

A free step counter and walking companion for Android and iPhone. No ads, no
account, no subscription: the features that pedometer apps usually charge for are
simply included.

## Download

**[Get the latest Android version](https://github.com/ali-awan-7359/Steps/releases/latest)**:
download the `.apk` file under *Assets* and open it on your phone. Android asks you
to allow installs from your browser or file manager the first time.

After that the app updates itself: it looks for a new version when it starts, and
*You > Settings > Check for updates* does so at any time. Version 1.0 has no
updater, so install 1.1 over it by hand; your steps are kept.

To bring in earlier steps from Samsung Health, let Samsung Health share with
Health Connect in its settings, then use *You > Settings > Connect* in this app.

For iPhone, see [below](#iphone).

## Features

- **Step counting** from the phone's own low-power sensor, with distance,
  calories, active time and an hourly chart
- **Race your usual day**: see whether you are ahead, and where today is heading
- **Quests, levels and badges**: three small quests a day, XP and 24 badges
- **Reports** by day, week, month and year, an activity calendar, records and
  personal insights
- **Workouts**: walk, run, hike or cycle with a GPS route, pace, climb, time per
  kilometre and automatic pausing, or indoors without GPS
- **Training plans**: First steps, Power walker and Couch to 5K, with a coach that
  tells you when to speed up and slow down
- **Wellbeing**: water, sleep, mood, fasting, weight and BMI, heart rate and body
  measurements
- **Virtual journeys**: walk the Camino or around the Moon with everyday steps
- **Shareable day card**, goals with streaks, reminders, backup and CSV export
- Dark, light and pure black themes in six colour gradients; metric or imperial

### Differences between the platforms

| | Android | iPhone |
|---|---|---|
| How steps are counted | Hardware step counter, read by a background service | Core Motion |
| Steps from before installing | No | Up to the last 7 days |
| Live notification, goal alert, home-screen widget | Yes | No |
| Pause counting | Yes | No |
| Coach without GPS | Yes | No, iOS suspends the app |
| Samsung Health and others, through Health Connect | Yes | No |
| Updates from inside the app | Yes | No |

Not included: sync with Apple Health, and a smartwatch app.

## Requirements

- Android 8.0 or later, on a phone with a step counter sensor
- iPhone with iOS 15 or later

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

### Publishing an update

Raise `version:` in `pubspec.yaml`, commit, push, then run

```sh
tool/release.sh "What is new"
```

It tests, builds, checks the signature and publishes a GitHub release. Installed
apps find it on their next start, or under *You > Settings > Check for updates*.
Keep a safe copy of the signing key: without it, no update can be installed over
the existing app.

`flutter test tool/preview_test.dart` draws the screens with made-up data into
`build/looks`.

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

Everything is stored on the phone. The app asks GitHub for new versions when it
starts; that request carries no personal data. Health Connect is used only if you
connect it, and stays on the phone. Map images come from OpenStreetMap, which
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
