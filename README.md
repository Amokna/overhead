# Overhead

A dedicated aircraft radar display for an iPhone SE (1st generation) on iOS 15. It shows a live map of nearby aircraft and picks the one overhead by itself: type, route, registration, phase, altitude and speed. No buttons, no account, no server, no monthly cost.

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

## Set your location

It starts at Toronto Pearson. Your real location is set on the phone and is never part of the code or the build.

Type this in Safari's address bar with your own numbers, then choose **Open**:

    overhead://location?lat=43.6532&lon=-79.3832&elev=100

`elev` is your height above sea level in metres and can be left out. The app stays at this place until you open another link. Requests to the flight data service round the location to about one kilometre.

## Keep it running

- **Lock it in place:** turn on Settings > Accessibility > Guided Access, open Overhead, then triple-press the Home button and press Start.
- **What iOS will not do:** an app cannot start itself after a reboot, a system update, a dead battery or a crash. Open it again by hand. TrollStore does not change this. Turn off automatic updates in Settings > General > Software Update.
- **Battery safety:** an old phone on a charger all day can develop a swollen battery. Keep it cool and in the open, look at it now and then, and stop using it if the screen lifts or the case bulges.

## Change settings

Everything is in `Overhead/Configuration/AppConfiguration.swift`: ranges, timing, units, colours, font sizes, night hours, brightness and data provider. Change it on GitHub and a new build starts.

Aircraft on the ground are hidden by default (`showsGroundedAircraft`), because an airport would fill the map.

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
| [adsbdb](https://www.adsbdb.com) | Routes | Looked up only for aircraft on show, remembered for 12 hours |
| [OurAirports](https://ourairports.com/data/) | `Airports.json` | Public domain |
| [Departure Mono](https://departuremono.com) | Font | SIL Open Font License, included |

`AircraftTypes.json` and `Airlines.json` were written for this project. Add a line to teach the app a new one. The adsb.fi terms do not mention round-the-clock use either way. Not for navigation.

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
- [ ] The screen dims at 22:00 and brightens at 07:00
- [ ] Leaving the app gives the old brightness back
- [ ] Memory: Settings > Privacy > Analytics & Improvements > Analytics Data has no new `JetsamEvent` files naming Overhead

## If something goes wrong

| Problem | Try |
|---|---|
| Build fails | Open the failed step and read the lines marked `error:`. The full log is saved as `build-log` |
| "Choose Xcode 26" fails | GitHub retired that machine image. Change `macos-26` and `Xcode_26` in `build.yml` |
| TrollStore won't install it | Make sure you chose the `.ipa` file, not a zip |
| The location link does nothing | Open Overhead once first, and check that the link starts with `overhead://` |
| Text looks smooth, not pixelated | The font didn't load. Check that `DepartureMono-Regular.otf` is in `Resources/Fonts` |
| NO LINK but Wi-Fi works | The data service may be down. The app keeps trying, up to 5 minutes apart |
