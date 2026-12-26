<img src="assets/icon/icon.png" width="88" alt="">

# Lift Flow

A gym tracker for Android that keeps everything on the phone. There is no account, no server and no advertising, and the app does not even ask for access to the internet.

<p>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/home-dark.png">
    <img src="docs/images/home-light.png" width="32%" alt="Home: the training days of this week, a button that starts the next workout, and the templates">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/workout-dark.png">
    <img src="docs/images/workout-light.png" width="32%" alt="A running workout: two bench press sets are done, the plates for the next one are drawn on a bar, and the rest timer counts down">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/progress-dark.png">
    <img src="docs/images/progress-light.png" width="32%" alt="Progress: a calendar of all training days, the volume of each week and the balance between muscles">
  </picture>
</p>

## Features

**Log a workout**

- Weights, body weight with added or assisted load, reps only, time and distance. The sets of the last session are next to the new ones.
- Warm-up, drop, failure and AMRAP sets, supersets and circuits, notes, and effort as RPE or RIR.
- Common exercises are suggested, so a first workout needs no setup. Your own are set up in a few taps with pictures, and their name often answers the questions.
- The next weight is suggested once every set reached the top of its rep range, and a picture of the bar shows which plates to load.
- The rest timer starts by itself. Skip and +30 s also work from the lock screen.
- Records show up while you log. A workout you forgot to finish can end at its last set.

**Plan and look back**

- Templates in folders, with a type and a target for every set.
- History with search, filters and a calendar. Past workouts can be added and edited.
- Volume per week, balance between muscles, estimated one-rep maxes, records, and body weight with a 7-day average.

**On the phone**

- A home-screen widget, app shortcuts for recent templates, and reminders on training days.
- Light, dark and pure black themes, Material You colors, and a layout for tablets.
- An optional app lock with the fingerprint, face or PIN of the phone.
- Backups as a JSON file, and a CSV export for spreadsheets.

## Install

Needs Android 7 or newer.

1. Download the APK that ends in `arm64-v8a` from the [latest release](https://github.com/nilsbtr/lift-flow/releases/latest). The one that ends in `armeabi-v7a` is for old phones with a 32-bit processor.
2. Open it on the phone and allow the installation when Android asks.

Newer versions install over the old one and keep your data. The app does not look for updates by itself, and it is not in the Play Store.

There is an iOS project in the repository, but only Android is developed and tested.

## Development

Needs [Flutter](https://docs.flutter.dev/get-started/install) with Dart 3.13.4 or newer, and the Android SDK.

```sh
flutter pub get
flutter run
```

| Command                           | What it does                                                           |
| --------------------------------- | ---------------------------------------------------------------------- |
| `flutter analyze`                 | Lint and types                                                         |
| `flutter test`                    | Tests of the logic, the database, its migrations and the screens       |
| `flutter build bundle`            | Finds compile errors that the two above miss, without the Android SDK  |
| `flutter build apk`               | Release build, signed with a debug key                                 |
| `dart run build_runner build`     | Generates the database code after a change to `lib/data/database.dart` |
| `dart run flutter_launcher_icons` | Builds the launcher icons from `assets/icon/`                          |

## Structure

```
lib/
  data/        tables, repositories and backups
  domain/      units, records, stats, plates and supersets, without any framework
  features/    the screens, one folder for each tab
  services/    notifications, app lock, shortcuts and the home-screen widget
  theme/       colors, type, spacing and icons
  widgets/     shared widgets and charts
  providers.dart, router.dart, app.dart, main.dart
android/       also holds the native code of the widget
assets/        icons, drawings, fonts and the launcher icon
drift_schemas/ every version of the database, for the migration tests
test/
docs/          how to publish a release, settings of the repository
```

It is built with [Riverpod](https://riverpod.dev) for state, [go_router](https://pub.dev/packages/go_router) for navigation and [drift](https://drift.simonbinder.eu) on SQLite for data. [AGENTS.md](AGENTS.md) describes the architecture and the conventions in detail, for people and coding agents alike.

## Your data

- Everything is in one SQLite database on the phone. Weights are stored in kg, times in seconds and distances in metres, and converted for display.
- Android's own backup can copy the database to your Google account. You can turn that off in the settings of the phone.
- A backup file is JSON that is not encrypted. Importing one checks it first and then replaces all data at once. Files from older versions of the app still work.
- The CSV export is for spreadsheets and cannot be imported.

## Contributing

Bug reports and ideas are welcome as [issues](https://github.com/nilsbtr/lift-flow/issues/new/choose). Pull requests from outside are closed, see [CONTRIBUTING](.github/CONTRIBUTING.md). Please report security problems [in private](.github/SECURITY.md).

## Credits and license

The code is available under the [MIT license](LICENSE). It includes the work of others:

- The icons are from the free [Streamline Flex](https://www.streamlinehq.com) set ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). Some are drawn to match it.
- The fonts are Quicksand and Nunito Sans, both under the SIL Open Font License ([Quicksand](assets/fonts/Quicksand-OFL.txt), [Nunito Sans](assets/fonts/NunitoSans-OFL.txt)).
