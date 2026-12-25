# Overhead

An aircraft radar display for iPhone and Android, first made for an iPhone SE (1st generation) on iOS 15. It fits itself to any phone or tablet, upright or sideways. It shows a live map of nearby aircraft and picks the one overhead by itself: type, route, registration, phase, altitude and speed. No account, no server, no monthly cost, and nothing to press unless you want to.

## Build it (no Mac needed)

1. Create a repository on GitHub and put everything in this folder at its top level, including the `.github` folder. The branch must be called `main`.
2. Open the **Actions** tab. A build called **Build IPA** starts by itself. If it doesn't, open it and press **Run workflow**.
3. When it finishes, the IPA is under the run's Artifacts, which needs a GitHub sign-in. To make a public download instead, press **Run workflow** yourself and tick **Publish the IPA as a public release**.

Standard GitHub machines are free for public repositories. Private repositories have a monthly allowance, and Mac builds use it ten times faster. Nothing personal is stored in this project, so a public repository is fine.

## Install it

1. On the iPhone, open https://github.com/Amokna/overhead/releases/latest/download/Overhead.ipa in Safari and tap **Download**.
2. In the Files app, hold `Overhead.ipa`, choose **Share**, then **TrollStore**, then **Install**.
3. Open **Overhead**. To update later, install the new IPA the same way. Your location is kept.

The app uses only public Apple features and asks for no special permissions, so ordinary Apple signing also works.

## Android

The Android version is in `android`: the same logic, look, settings and data files, written in Kotlin. It needs Android 8 or newer.

1. The **Build APK** action builds and tests it. `Overhead.apk` is under the run's Artifacts.
2. Open the APK on the phone. Android asks once for permission to install from that app.
3. To update, install a newer APK over it. The location and settings are kept.

The key that signs the APK is in this public repository, so that every build can update the last one. Anyone could sign an APK with it, so only install files from people you trust. Before sharing the app widely, replace `android/sideload.keystore` with a key of your own.

On your own computer, with Android Studio: `cd android && ./gradlew :app:assembleRelease`. The tests draw every screen at several phone sizes and save them in `android/pictures`.

## Use it

- **HELP** opens the manual: what every line, colour and symbol means.
- **MENU** opens the settings: location, how often it switches aircraft, distances, what is shown, units, and the state of the data services.
- **MENU > LOOK** makes the top bar small or removes it (MENU then moves to the bottom right corner), and changes the colours: seven ready-made looks, one of them Christmas with snow, lights, a countdown and looping bells (**CHANGE COLOURS > MUSIC** turns them off; on the iPhone the silent switch does too), or your own for each part.
- **Zoom** with + and - on the map, or by pinching it: 5, 10, 25, 50 or 100 km around you.
- **Tap an aircraft on the map** to see that one for a minute.
- **Tap the aircraft type or its photo** to read about that model.

## Set your location

It starts at Toronto Pearson. Open **MENU > CHANGE LOCATION** and type a city, address or coordinates, or use the phone's own location. It is saved on the phone only and is never part of the code or the build. The flight data service gets it rounded to about one kilometre. Apple or Google looks up the places you type.

This link in Safari does the same: `overhead://location?lat=43.6532&lon=-79.3832&elev=100`

## Keep it running (iPhone)

- **Lock it in place:** turn on Settings > Accessibility > Guided Access, open Overhead, then triple-press the Home button and press Start.
- **What iOS will not do:** an app cannot start itself after a reboot, a system update, a dead battery or a crash. Open it again by hand. TrollStore does not change this. Turn off automatic updates in Settings > General > Software Update.
- **Battery safety:** an old phone on a charger all day can develop a swollen battery. Keep it cool and in the open, look at it now and then, and stop using it if the screen lifts or the case bulges.

## Change settings

Most choices are in the app under **MENU**. Font sizes, the classic colours, night hours, brightness, the data provider and the starting values are in `Overhead/Configuration/AppConfiguration.swift`. Change that on GitHub and a new build starts.

Aircraft on the ground are hidden by default, because an airport would fill the map.

## What the screen means

| Shown | Meaning |
|---|---|
| LIVE | Data arrived on time |
| LATE | An update is overdue. The age of the data is shown |
| NO LINK | No connection, or no data for 90 seconds |
| SIM | Simulation build. Every aircraft is invented |
| Outlined aircraft | Its position is old and no longer moving |
| ROUTE UNKNOWN | No route is listed, or the listed one doesn't match where the aircraft is |
| EST. PHASE | The phase is worked out from height, speed and climb. It is never broadcast by the aircraft |

Between updates, aircraft are moved along their track for at most 30 seconds. Altitude is the reported pressure altitude above sea level, not height above you.

## Data

| Source | Used for | Terms |
|---|---|---|
| [adsb.fi](https://adsb.fi) | Positions, registration, type | Personal, non-commercial use, 1 request a second, credit and link required. The app asks every 15 seconds |
| [adsb.lol](https://adsb.lol) | Optional replacement | Its server reported a limit of 500 requests a day, so the app asks at most every 3 minutes |
| [Virtual Radar Server standing data](https://github.com/vradarserver/standing-data) | About 632,000 built-in routes, airline names | CC0, public domain |
| [adsb.lol](https://vrs-standing-data.adsb.lol) and [adsbdb](https://www.adsbdb.com) | Newer routes | Looked up only for aircraft on show, remembered for 12 hours |
| [FAA Aircraft Characteristics Database](https://www.faa.gov/airports/engineering/aircraft_char_database) | Aircraft sizes | US government work |
| [Wikipedia](https://en.wikipedia.org) | One photo per kind of aircraft | Free licences, credited on the aircraft page. Fetched once by the phone, then kept |
| [OurAirports](https://ourairports.com/data/) | `Airports.json` | Public domain |
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | Map on Android | ODbL, credit required. Each map picture is kept for 30 days. The iPhone uses Apple's map |
| Kitty Paws | Christmas music | From a handwritten score supplied by the owner of this repository. Played with "Christmas Bells" from [GeneralUser GS](https://schristiancollins.com/generaluser.php) by S. Christian Collins |
| [Departure Mono](https://departuremono.com) | Font | SIL Open Font License, included |

Add a line to `AircraftTypes.json` or `Airlines.json` to teach the app a new one. The built-in routes date from December 2026. The adsb.fi terms do not mention round-the-clock use either way. Not for navigation.

## Simulation build

In **Actions > Build IPA > Run workflow**, tick the simulation box. The result is called `Overhead-SIMULATION` and shows SIM on screen. The code for invented aircraft is left out of normal builds. Installing either version replaces the other.

## Tests

`swift test` runs on Mac or Linux, and in every GitHub build before the app is compiled. The tests cover decoding, missing and invalid data, distances, selection, phases, expiry, trails, route caching, retry timing, night hours, layout sizes and text widths.

### Checks on the phone

| Check | 1 hour | 8 hours | 24 hours |
|---|---|---|---|
| Still running and showing LIVE | | | |
| Phone is warm, not hot | | | |
| Battery is not draining while plugged in | | | |
| Selected aircraft changes calmly, about every 25 seconds | | | |

Do these once:

- [ ] No text is cut off, in landscape and portrait
- [ ] Apple's logo and legal notice are visible on the map
- [ ] Turn Wi-Fi off: NO LINK appears. Turn it on: LIVE returns without a touch
- [ ] The brightness stays where you set it (night dimming is off; turn it on with `dimsAtNight`)
- [ ] Memory: Settings > Privacy > Analytics & Improvements > Analytics Data has no new `JetsamEvent` files naming Overhead

## If something goes wrong

| Problem | Try |
|---|---|
| A build fails without starting | GitHub had no Mac free. Press **Re-run**, or **Run workflow** with the Intel machine |
| Build fails | Open the failed step and read the lines marked `error:`. The full log is saved as `build-log` |
| "Choose Xcode 26" fails | GitHub retired that machine image. Change `macos-26` and `Xcode_26` in `build.yml` |
| TrollStore won't install it | Make sure you chose the `.ipa` file, not a zip |
| The location link does nothing | Open Overhead once first, and check that the link starts with `overhead://` |
| Text looks smooth, not pixelated | The font didn't load. Check that `DepartureMono-Regular.otf` is in `Resources/Fonts` |
| ROUTE UNKNOWN on airline flights | Look at **MENU > STATUS**. The built-in list works without the online services, but some flights are in neither |
| No aircraft photo | It needs Wikipedia once per model. The app tries again after 10 minutes |
| NO LINK but Wi-Fi works | The data service may be down. The app keeps trying, up to 5 minutes apart |
