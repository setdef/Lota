<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Building a Game for iPhone, iPad, and Android

This guide takes your game's folder to an app on a phone, and on to the files that the App Store and Google Play take. You build Lota's engine for the phone, put your game in a project of [Fledge](https://github.com/setdef/Fledge)'s, and have Fledge write an Xcode project for iPhone and iPad, or a Gradle project for Android. From there, you build, sign, and submit the app as you would any other, with your own Apple account and your own Android key.

If your game is only for iPhone and iPad, and it's in a GitHub repository, [the iOS kit](ios-kit.md) does most of this for you in CI. It has no counterpart for Android.

Phone and tablet support is experimental. Before you start, read [what differs on a phone](phone-behavior.md), which has the versions that a phone needs and the known problems.

## What you need

For both systems:

- A clone of Lota's repository with its submodules. The gem that you install for desktops has no phone engine in it.
- Ruby 4.1 with Bundler, Git, CMake 3.21 or newer, and Ninja, all on your `PATH`.
- The network. Bundler installs Fledge, and Fledge downloads a Ruby for each phone the first time that it builds.

For iOS and iPadOS, a Mac with:

- Xcode 16 or newer, with its iOS platform and its command line tools.
- An Apple ID, to run the app on a device, or an Apple Developer account, to send it to the App Store.

For Android, on x86-64 Linux:

- A JDK, 17 or newer.
- The Android SDK with its `platform-tools`, and the Android NDK 30.0.16248370.
- `make` and a shell.

The SDK starts as its command-line tools. Download "Command line tools only" for Linux from [Android Studio's download page](https://developer.android.com/studio), and unpack the zip's `cmdline-tools` folder as `cmdline-tools/latest` in a folder for the SDK, such as `~/Android/Sdk`. Then accept the licenses and install the rest:

```sh
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
yes | sdkmanager --licenses
sdkmanager "platform-tools" "ndk;30.0.16248370"
export ANDROID_NDK_ROOT="$ANDROID_HOME/ndk/30.0.16248370"
```

On x86-64 Linux with no Android SDK at all, `bundle exec rake android:ndk` in Lota's clone installs the same NDK into `tmp/android/ndk`, checking the download's SHA-256, and prints the `ANDROID_NDK_ROOT` to export; that is enough to build Lota's parts and run `fledge android project`, though not Gradle.

Gradle installs Android's platform 36 and its `build-tools` the first time it builds the app, so that first build needs the network. Build Lota's Android libraries on Linux. Ubuntu 24.04 has what they need.

## Build Lota's parts

Clone Lota, here into `~/Lota`, and install what it's built with:

```sh
git clone --recurse-submodules https://github.com/setdef/Lota.git ~/Lota
cd ~/Lota
bundle install
```

For iOS, build SDL3 into `tmp/ios/sdl3`. LÖVE's other libraries for iOS come prebuilt, in `vendor/love-apple-dependencies`, beside Apple's frameworks.

```sh
bundle exec rake ios:sdl3
```

For Android, with `ANDROID_NDK_ROOT` set, build SDL3 and LÖVE's other libraries into `tmp/android/deps`. The next time, the task builds only what changed.

```sh
bundle exec rake android:deps
```

Then make `tmp/phone/lota`, the folder of Lota's that your project uses:

```sh
bundle exec rake phone:gem
```

> [!WARNING]
> Point your project at `tmp/phone/lota`, and never at the clone. The app gets every file in the folder that you name.

Run these again after you pull a new version of Lota.

Lota's engine compiles each time that Fledge writes your project, for a device and for a Simulator or an emulator, so that takes several minutes. [A prebuilt engine](#use-a-prebuilt-engine) makes it shorter.

## Lay out the project

A phone project is a folder of its own, beside your game's. Everything in it goes into the app, but for what Git ignores there. Your game goes in `game`, in a folder named for its `t.identity`, here `MyGame`:

```
MyGame-phone/
  Gemfile
  fledge.kdl
  main.rb
  game/MyGame/       a copy of your game folder: conf.rb, main.rb, assets
```

Copy the game in:

```sh
mkdir -p ~/MyGame-phone/game
cp -R path/to/my_game ~/MyGame-phone/game/MyGame
```

`main.rb` starts the game:

```ruby
# frozen_string_literal: true

RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
require "lota"
exit Lota::Boot.new(File.join(__dir__, "game", "MyGame"), ARGV, fused: true).call
```

The `Gemfile` names Lota's folder and Fledge's version:

```ruby
# frozen_string_literal: true

source "https://rubygems.org"

gem "lota", path: "/Users/you/Lota/tmp/phone/lota"
gem "fledge", "0.37.2", group: :development
```

Keep Fledge in the `development` group. The app gets only the gems outside every group, and Fledge has a second Ruby in it. If your game has gems, add them here, outside every group.

`fledge.kdl` has the app's name, its identifier, its version, and where Lota's gem has its hosts:

```kdl
name "MyGame"
identifier "com.example.MyGame"
version "1.0.0"
ios {
    host "ext/lota/phone/host/ios" gem="lota"
}
android {
    host "ext/lota/phone/host/android" gem="lota"
}
```

`name` is the Xcode target's and the app's name, in letters and digits. The identifier is the reverse-DNS name the App Store and Google Play know the app by, under a domain of yours in place of `example.com`; changing it later makes a new app. The app's version comes from here, since a game's `t.version` names the version of LÖVE it was written for.

Last, tell Bundler where Lota's clone and its builds are, and lock the `ruby` platform, which Fledge builds a phone's gems for. The clone's bundle has Rice, and your project's doesn't, so ask for its folder in `~/Lota`. If Fledge stops with `RICE_DIR () holds no include/rice/rice.hpp`, that step found nothing.

```sh
cd ~/Lota
rice=$(bundle info rice --path)
cd ~/MyGame-phone
bundle config set --local build.lota "--with-lota-source=$HOME/Lota --with-lota-sdl3=$HOME/Lota/tmp/ios/sdl3 --with-rice-dir=$rice"
bundle lock --add-platform ruby
bundle install
```

For Android, name Android's libraries instead:

```sh
bundle config set --local build.lota "--with-lota-source=$HOME/Lota --with-lota-android-deps=$HOME/Lota/tmp/android/deps --with-rice-dir=$rice"
```

## Put the notices in the app

Whoever you give the app to is owed the licenses and notices of what is in it. Write them into your project before Fledge writes the phone's, and again after you pull a new version of Lota. In the clone, run the one for your system:

```sh
bundle exec rake "ios:notices[$HOME/MyGame-phone]"
bundle exec rake "android:notices[$HOME/MyGame-phone]"
```

It writes `NOTICES.txt`, with Lota's license and those of the engine and its libraries. On Android, it also copies OpenAL Soft's source into the project's `sources` folder, since that library's license asks for it. FreeType's license asks for a credit in your game's documentation too, in the words that `NOTICES.txt` quotes. [Licenses](how-apps-work.md#licenses) explains what these mean for your game.

## Build for iPhone and iPad

`fledge ios project` writes the Xcode project, `dist/MyGame-ios`, with Ruby and Lota for both the device and the Simulator:

```sh
bundle exec fledge ios project
open dist/MyGame-ios/MyGame.xcodeproj
```

In Xcode, choose a Simulator and press Run. As it builds, Xcode makes a framework of each compiled library, Lota's and Ruby's, so the first build takes the longest. For a device, choose your team under Signing & Capabilities, connect the device, turn on its Developer Mode, and press Run.

From the command line, build for the Simulator, run the game there, and read what it printed:

```sh
cd dist/MyGame-ios
xcodebuild -project MyGame.xcodeproj -scheme MyGame -configuration Debug -sdk iphonesimulator -derivedDataPath build build
xcrun simctl boot "iPhone 17 Pro"
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/MyGame.app
xcrun simctl launch booted com.example.MyGame
xcrun simctl spawn booted log show --last 5m --predicate 'subsystem == "com.example.MyGame"'
```

For a device connected by cable, build with your team, then install and launch with `devicectl`:

```sh
xcodebuild -project MyGame.xcodeproj -scheme MyGame -configuration Debug -destination generic/platform=iOS \
  -derivedDataPath build DEVELOPMENT_TEAM=YOURTEAMID -allowProvisioningUpdates build
xcrun devicectl list devices
xcrun devicectl device install app --device DEVICE build/Build/Products/Debug-iphoneos/MyGame.app
xcrun devicectl device process launch --device DEVICE com.example.MyGame
```

The game's output goes to the device's unified log, which Console.app shows once you select the device there. To read it in the terminal instead, launch with `--console` and `OS_ACTIVITY_DT_MODE` set, which leaves the output on the app's own streams for `devicectl` to show; `-e` takes the game's environment as JSON:

```sh
xcrun devicectl device process launch --device DEVICE --console -e '{"OS_ACTIVITY_DT_MODE":"1"}' com.example.MyGame
```

A game that quits [starts again](phone-behavior.md#quitting-and-restarting), so `devicectl` goes on waiting. End the app with `xcrun devicectl device process terminate --device DEVICE --pid PID`, where `xcrun devicectl device info processes --device DEVICE` lists its PID.

### If the device refuses the app

Check these first:

- **Developer Mode is off.** Turn it on in Settings, Privacy & Security, Developer Mode, and let the device restart.
- **There is no signing certificate.** A team has none until the first build with `-allowProvisioningUpdates` makes one.
- **The device is trusted but not paired.** If `devicectl manage pair` fails with a transport error, unplug the cable and plug it in again.
- **A free Personal Team has limits.** It signs only a few apps on a device, and each stops opening after about a week, until you build it again. The first launch also needs Settings, General, VPN & Device Management, and trusting the developer.
- **Xcode does not know the device's iOS.** An older Xcode cannot install on a newer iOS.
- **The game prints nothing to the log.** Keep `OS_ACTIVITY_DT_MODE` out of the scheme's environment. With it set, the host leaves the game's output on its own streams, so the unified log gets none of it.

### For the App Store

Archive the app with your team, then export it as an IPA:

```sh
xcodebuild archive -project MyGame.xcodeproj -scheme MyGame -destination generic/platform=iOS \
  -archivePath build/MyGame.xcarchive DEVELOPMENT_TEAM=YOURTEAMID -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/MyGame.xcarchive -exportPath build/ipa \
  -exportOptionsPlist ExportOptions.plist -allowProvisioningUpdates
```

`ExportOptions.plist` names the method, `app-store-connect` for the App Store or `release-testing` for devices you register, and your `teamID`. Xcode's Organizer writes one when you export there once. Or archive from Xcode (Product, and then Archive) and distribute from the Organizer.

An App Store listing also needs a privacy manifest, `PrivacyInfo.xcprivacy`, that says why your app calls certain functions of iOS. Fledge writes `Host/PrivacyInfo.xcprivacy` with the two entries that Lota needs: file timestamps (`NSPrivacyAccessedAPICategoryFileTimestamp`, reason `C617.1`), and system boot time (`NSPrivacyAccessedAPICategorySystemBootTime`, reason `35F9.1`). You change it in three cases:

- **You put a `Host/PrivacyInfo.xcprivacy` in [a host of your own](#change-what-starts-the-app).** It replaces Fledge's, so repeat both entries in it.
- **Your game shows the player a file's date,** from `Lota::Filesystem::Info#modtime` for example. Add the reason `DDA9.1` to the file timestamp entry.
- **Your game opens files that the player chose.** Add `3B52.1` to the same entry.

If App Store Connect asks for a category that isn't here, add it to your manifest, and [tell us](https://forum.setdef.com/c/lota).

## Build for Android

`fledge android project` writes the Gradle project, `dist/MyGame-android`, with Ruby and Lota for `arm64-v8a` and `x86_64`:

```sh
bundle exec fledge android project
cd dist/MyGame-android
./gradlew assembleDebug
```

The debug APK, in `build/outputs/apk/debug`, is signed with the Android SDK's debug key. Install it on an emulator or on a phone with USB debugging on, and read what the game prints:

```sh
adb install -r build/outputs/apk/debug/*.apk
adb shell am start -n com.example.MyGame/org.setdef.fledge.host.MainActivity
adb logcat
```

### For Google Play

Build the release App Bundle, and a release APK for anywhere else. Gradle leaves both unsigned, so sign them with your own key, which `keytool` makes once:

```sh
./gradlew assembleRelease bundleRelease
keytool -genkeypair -keystore release.jks -alias release -keyalg RSA -keysize 4096 -validity 10000
jarsigner -keystore release.jks build/outputs/bundle/release/*.aab release
zipalign -f -P 16 4 build/outputs/apk/release/*-unsigned.apk MyGame-aligned.apk
apksigner sign --ks release.jks --out MyGame.apk MyGame-aligned.apk
```

`zipalign` and `apksigner` are in the SDK's `build-tools`. Upload the `.aab` to Google Play, which signs what it delivers with its own key once you enroll in Play App Signing; keep `release.jks` as your upload key. Or name the key in a `signingConfigs` block of `build.gradle`.

Fledge writes the project afresh each time, so keep such a change in [a host of your own](#change-what-starts-the-app), as its `build.gradle`. Begin that file as Fledge's does, with its `plugins` block and `apply from: 'fledge.gradle'`, and write your settings after them. Don't set `useLegacyPackaging`, which `fledge.gradle` sets to `true`: Ruby loads its native libraries, Lota's extension among them, only once the package installer has unpacked them, and `fledge android project` refuses a `build.gradle` that sets it to `false`.

### Decide what Back does

Android's Back button closes your game, after `Lota.keypressed` and `Lota.quit`. To handle it yourself, add this inside `<application>` in `src/main/AndroidManifest.xml` of [a host of your own](#change-what-starts-the-app):

```xml
<meta-data android:name="SDL_ENV.SDL_ANDROID_TRAP_BACK_BUTTON" android:value="1" />
```

### Play a `.lota` on Android

Lota's app for Android plays a `.lota` that you tap in a file manager, or share to it. It's a quick way to try a game on a phone without a project of its own, if the game has no gems. Releases don't have it, so build it in the clone, and install it on a phone with USB debugging on:

```sh
bundle exec rake android:deps
bundle exec rake android:player
adb install -r dist/android-player/project/dist/Lota-android/build/outputs/apk/debug/*.apk
```

Android offers Lota's app for other files of a type that it doesn't know, too. The app says when it can't load one.

## Use a prebuilt engine

Each release of Lota has its engine built for phones, so that Fledge compiles only the small part that depends on Ruby. A build that uses it needs neither SDL3 nor the libraries that `rake android:deps` builds.

In your phone project, tell Bundler where Rice is, and leave out the rest:

```sh
bundle config set --local build.lota "--with-rice-dir=$rice"
```

The build downloads the engine from the release, checks its SHA-256, and keeps it in `~/.cache/lota/phone-engine`. Before each request, it prints the file, the address, and the folder on standard error. Lota leaves an address's user, password, query, and fragment out of what it prints. It uses the engine only if it was built from the same files as your clone's. Otherwise it stops, and says to build from source.

| Option in `build.lota` | What it does |
| --- | --- |
| `--with-lota-source=DIR` | Builds the engine from the clone at `DIR`. |
| `--with-lota-sdl3=DIR` | Takes iOS's SDL3 from `DIR`, for a build from source. |
| `--with-lota-android-deps=DIR` | Takes Android's libraries from `DIR`, for a build from source. |
| `--with-rice-dir=DIR` | Compiles Lota's Ruby extension with the Rice at `DIR`. |
| `--with-lota-engine-url=URL` | Downloads from a mirror of the release's files, at a web address or a `file://` folder. |
| `--with-lota-engine-cache=DIR` | Keeps the downloads in `DIR`. |

## Change what starts the app

An app starts through a *host*: a few files in Objective-C or Java that open the screen and run your game's Ruby. Lota has one for each system. To change it, copy it into your project:

```sh
cp -R ~/Lota/tmp/phone/lota/ext/lota/phone/host host
```

Then name the copy in `fledge.kdl`, without `gem`: `host "host/ios"`, or `host "host/android"`. Compare your copy with Lota's when you move to a newer Lota.

**On iPhone and iPad,** `Host/Info.plist` has the orientations, the name under the icon (`CFBundleDisplayName`), and [the sound's category](phone-behavior.md#sound-and-the-silent-switch). `Host/main.m` runs the game. Keep the class `LotaApplication` in it, and `NSPrincipalClass` in `Info.plist`, which names it. Without them, a game that starts in landscape on iOS 27 gets a portrait window, cut off on one side.

**On Android,** `AndroidManifest.xml` asks for OpenGL ES 3.0, vibration, and a full screen, and `MainActivity.java` runs the game. Keep two things:

- the values of `android:configChanges` in the manifest. Without them, Android ends your game when the player turns on dark mode, or changes the font, the language, or the display's size.
- `gamePaused` and `createSDLSurface` in the activity. Without them, the game can crash as it leaves the screen.
