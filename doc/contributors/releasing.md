<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Releasing Lota

A game that depends on Lota installs it as a gem, and Lota's gem compiles nothing at install, so each platform gets a precompiled gem of its own ([packaging.md](design/packaging.md)). Building those gems by hand on five machines, and checking each one, is slow and easy to get wrong. A release that waits for someone to remember it waits too long, and one that waits for trunk to stand still never comes. So nobody makes a release: when a full run passes on trunk and [CHANGELOG.md](../../CHANGELOG.md) lists something new, [Cutter](https://github.com/setdef/Cutter) releases that run's commit, from the files that run built and tested, however far trunk has moved on since. To release a change, land it with its changelog entry.

Cutter is setdef's set of reusable workflows for this, and its other repositories release the same way. This page says what is Lota's own. [Cutter's reference](https://github.com/setdef/Cutter/blob/v0.10.21/docs/reference/release.md) has the rest, message by message.

Lota takes Cutter's workflows by the SHA of a release's commit, and its command line, in `mise.toml`, by the same release's version. To move to a newer one, change every `setdef/Cutter` line in `.github/workflows`, the schema's address in `.config/cutter.yml`, and the version in `mise.toml` together, and run `mise lock` ([development.md](development.md), "Moving Ruby's pin").

## Who releases

Whoever lands a changelog entry on trunk, people and agents alike, up to 1.0.0 and after it. 1.0.0 itself is the maintainer's: Cutter never picks it, and GitHub lets only an admin of the repository create its tag ([1.0.0](#100)).

Publishing to RubyGems.org is the maintainer's alone, and never part of a release. Bundler's `rake release` task would push to RubyGems, so the Rakefile makes it refuse, along with the tasks it runs.

## The version

Cutter works out each version from the last release's tag and from what `[Unreleased]` lists since ([How Cutter picks a version](https://github.com/setdef/Cutter/blob/v0.10.21/docs/explanation/versions.md)). Before 1.0.0, a breaking change raises MINOR (0.1.0 to 0.2.0) and anything else raises PATCH (0.1.0 to 0.1.1). An entry is breaking when it starts with `**Breaking:**`, in bold with the colon inside, or stands under `### Removed`.

An entry is easy to forget, or to write without the mark, so `rake api:check` looks for them, in the pre-push hook, in each push's quick gate, and in the full run. It compares the API that sig/ declares under `Lota`, the signatures of lib/ and of the extension, with the API at the last release's tag (`tasks/api_diff.rb`). Each method, attribute, constant, class, module, or type that was removed or changed needs a breaking entry that has its name. The check fails when one is left, and prints each that is, as it was and as it is now.

A method counts as changed when one of its old overloads has no new overload that takes every call the old one took and returns nothing it did not promise. A wider parameter, a new optional parameter, or a narrower return keeps it; so does a type alias or a subclass that covers the old type. Anything else counts as changed, so the check errs toward asking.

Answer it in one of three ways:

- **Mark the break.** Write the name in the **Breaking:** entry, in backticks, with its class or module: `` `Lota::Audio.pause` ``. When an entry has several names, the class or module is needed once, as in `` `Lota::Audio.stop` and `pause` ``. An entry for a class or module that is gone covers what was in it.
- **Restore the API,** or its signature, if you didn't mean to change it.
- **Say that no game can break,** as when only Lota calls the method, or a signature now states what the method always took. Add a trailer to the commit, with the names as the check prints them and the reason:

  ```
  Not-breaking: Lota::Native::Mesh#set_vertex, Lota::Variant::token (only Lota uses them)
  ```

The check reads the trailers of every commit since the last release's tag, so a trailer in a later commit counts too, and none outlives the release. An entry or a trailer covers its names until then: when you break the same method in another way, edit its entry.

A changelog that Cutter can't read, such as one with a heading that isn't Keep a Changelog's, stops every release, so the pre-push hook and both gates run `rake lint:changelog` ([development.md](development.md)).

## 1.0.0

1.0.0 freezes Lota's API, so it ships only on the Ruby it will live on, Ruby 4.1.0, and on Fledge's runtimes built on it, as the maintainer decided on 2026-11-09 ([packaging.md](design/packaging.md), "Platform gems"). A run that would release 1.0.0 or later fails before it builds anything unless its commit pins a released Ruby, not a preview such as `4.1.0-preview2` or a release candidate. The job **Decide the version** reads the Ruby's version from the names of the downloads in the commit's `mise.lock`, and refuses when they name none, or more than one (`tasks/release_version.rb`).

1.0.0 does not wait for LÖVE 12.0. `vendor/love` pins a commit of LÖVE's `main` branch, where 12.0 is developed, and 12.0 has no release date, so the maintainer decided on 2026-11-12 that 1.0.0 ships on the pinned commit. A move of the pin after that is a change like any other: the API check marks what LÖVE renamed or removed as breaking, so it ships in a major release, and what LÖVE added ships in a minor one.

Before you tag it, check the commit:

```sh
bundle exec rake "release:ruby[1.0.0,SHA]"
```

> [!WARNING]
> Nobody can move or delete a version's tag, and Cutter releases nothing else until the tag `v1.0.0` has its release. A tag on a commit that can't release uses 1.0.0 up.

Then follow Cutter's [Release 1.0.0](https://github.com/setdef/Cutter/blob/v0.10.21/docs/how-to/release-1.0.md#release-100). `v1.0.0` is the only tag whose push starts a run here.

## What a release carries

**The notes** are the entries that `[Unreleased]` lists at the released commit and no earlier release had.

**The version** is stamped into the gems as CI builds them, never committed. In the repository, `Lota::VERSION` is `0.0.1.dev`, and so is any gem built from a clone, which sorts before every release, so `gem build`, `rake package:native`, `lota fuse`, and `bundle exec` all work in a clone with no tags fetched. In CI, the job **Decide the version** settles it before anything is built, and each job that builds a gem, or fuses with one, writes that version into lib/lota/version.rb and Gemfile.lock first (`.github/actions/version`, `rake "release:stamp[0.4.0]"`). The gems a release publishes are then the gems that run built and verified, and `Lota::VERSION` in them is the release's. A phone app has no published gem to install, so it is built from a clone, and the clone's tag is what knows its version: `rake phone:gem`, which lays out the gem a phone project names, stamps the version of a release tag on the clone's commit the same way, and puts the clone's files back afterward (doc/guide/phones.md).

**The phone engines** are LÖVE's engine and its libraries, built for each iOS slice and Android ABI by `.github/workflows/phone-engine.yml` from the commit being released, with its version, so a phone build can fetch them instead of compiling LÖVE ([the phone guide](../guide/phones.md), "Prebuilt engines"). A phone build fetches only the bytes `ext/lota/phone/engines.txt` pins, by release and checksum, and those checksums exist only once the engines are built, after the commit is picked. So the release never pins its own engines in its commit or its precompiled gems, which would mean writing to trunk first, or holding every gem's build until the engines are built. Two things carry the pin instead. **The source gem**, `lota-0.4.0.gem`, is built by the job that gathers the release's files, once the engines exist, with the version stamped in and `ext/lota/phone/engines.txt` written into the working tree for this release, uncommitted, as the version is (`rake "release:source[DIR,0.4.0]"`). On a desktop its install stops and names the precompiled gems, as it always has; a phone build, which takes a gem's plain `ruby` build, fetches this release's engines from it, with no clone of Lota. And CI pins them on trunk once the release is out ([After a release](#after-a-release)), so a clone of trunk fetches the newest release's engines.

**The phone extensions** are Lota's extension, built by the same workflow for each iOS slice and Android ABI against those engines, inside a real phone project on the phone Ruby of the Fledge Lota pins (`.github/phones/extension_build.sh`), so a phone build fetches it too and compiles only its three-line entry point. They are pinned beside the engines, in the same file and in the same two places. Each records the files it was built from and the Ruby it was built for, so a gem whose own files differ, as a clone of trunk does between releases, compiles its extension against the prebuilt engine instead, and a phone Ruby of another ABI is refused ([the phone guide](../guide/phones.md), "Prebuilt engines").

**The apps** are Lota's app, which plays a `.lota` as LÖVE's app plays a `.love`, and the fuser, which makes a `.lota` into an app of its own ([packaging.md](design/packaging.md), "A game in one file"), for each desktop, as a LÖVE release publishes LÖVE's app. Each comes as the archive a person unpacks, and on macOS and Windows the installer Fledge writes beside it, a disk image or a setup program. The fuse workflow builds them in the same run as `rake player` and `rake fuser` do, from the gems that run built, and runs each before the release job takes them (`rake "release:apps[DIR,FROM,PLATFORM...]"`). Each carries the release's version as its own, as LÖVE's app carries LÖVE's. GitHub stores an asset whose name has a space under another name, so the fuser's files are published with a period for the space, as `Lota.Fuser-arm64-darwin.dmg`, the name SHA256SUMS lists.

## Before anything is published

Every job of the run has to pass. Cutter checks that, and holds the release when one failed or was skipped.

Each platform's gate, or on Windows its build job, builds a gem and records its SHA-256. Its delivery job checks that SHA-256, installs the gem into an empty `GEM_HOME` on a runner that did not build it, runs Lövetest from it, checks the SHA-256 again, and uploads the gem it verified ([ci.md](ci.md), "The gem's checks").

Windows has no gate. Its build job builds the engine with MinGW, runs the Windows checks, builds the gem, and then runs Lota's tests, Lövetest's among them, on Mesa's software OpenGL, as LÖVE's own Windows CI runs Lövetest. A runner has no GPU and no audio device, so only a Windows PC proves that a gem draws on a GPU, takes real input, and plays through a real audio device ([windows.md](windows.md)).

The same run checks the phone route, the iOS kit, both as Lota's CI and as a game's CI call it, and `lota fuse` on every platform, with the gems the run built, and builds the four phone engines and the four phone extensions, each kind with its SHA256SUMS (the job **Phone engines**), the extensions inside a `fledge build` whose second build, from both kinds of bundle, must compile none of Lota. The phone route builds its engine from source, so nothing in the run builds a phone app from the engines it publishes; `phone-engine-match.yml`, run by hand, builds them again on other runners, checks they are the same bytes, and checks that a phone build from them matches one from source.

The job **Release files** then gathers what the release publishes in one artifact, `release`, and fails when:

- there is not exactly one verified gem of the version for each platform, or a gem's name, specification, or SHA-256 disagrees with the one its delivery job verified,
- the phone engines are not one for each target with the SHA256SUMS their job wrote, or one is not the bytes that SHA256SUMS names (`rake "release:engines[DIR,FROM]"`), and the same for the phone extensions (`rake "release:extensions[DIR,FROM]"`),
- the source gem it builds is not lota of the version for every platform, does not carry the pin of this release's engines and extensions, or installs on that job's runner instead of stopping with the message that names the precompiled gems,
- a platform has no artifact of Lota's app or of the fuser, or one holds anything but the archive and the installer Fledge writes for it and the lockfile it was built from, or the release already holds one of their files (`rake "release:apps[DIR,FROM,PLATFORM...]"`).

Cutter tags the commit, writes a SHA256SUMS of the artifact's files, and publishes them as "Lota 0.4.0":

```
lota-0.4.0-arm64-darwin.gem
lota-0.4.0-x86_64-linux-gnu.gem
lota-0.4.0-aarch64-linux-gnu.gem
lota-0.4.0-x64-mingw-ucrt.gem
lota-0.4.0-aarch64-mingw-ucrt.gem
lota-0.4.0.gem
lota-engine-ios-arm64.tar.gz
lota-engine-ios-arm64-simulator.tar.gz
lota-engine-android-arm64-v8a.tar.gz
lota-engine-android-x86_64.tar.gz
lota-extension-ios-arm64.tar.gz
lota-extension-ios-arm64-simulator.tar.gz
lota-extension-android-arm64-v8a.tar.gz
lota-extension-android-x86_64.tar.gz
Lota-arm64-darwin.tar.gz
Lota-arm64-darwin.dmg
Lota-x86_64-linux.tar.gz
Lota-aarch64-linux.tar.gz
Lota-x64-mingw-ucrt.zip
Lota-x64-mingw-ucrt-setup.exe
Lota-aarch64-mingw-ucrt.zip
Lota-aarch64-mingw-ucrt-setup.exe
Lota.Fuser-arm64-darwin.tar.gz
Lota.Fuser-arm64-darwin.dmg
...
Lota.Fuser-aarch64-mingw-ucrt-setup.exe
SHA256SUMS
```

The fuser's files follow the app's, platform by platform. Each app's archive is about as large as a fused game's, some 58 MB on Linux, so the apps add about a gigabyte to the gems and phone bundles, which came to some 200 MB in 0.7.1.

No workflow stores a token of anyone's. Cutter uses the token GitHub gives the run, and where GitHub refuses that one, setdef's GitHub App: GitHub won't let a run tag a commit whose workflow files differ from trunk's newest, and a push may change one while a run goes on. The App's ID is the variable `RELEASE_APP_ID`. Its key is the secret `RELEASE_APP_PRIVATE_KEY` of the environment `release`, which only runs for trunk, a `release/` branch, or a version's tag may use.

### A run that didn't compare every game

The GPU of a macOS runner can hang under LÖVE and Lota alike, and a parity test then has nothing to compare Lota with, so it is skipped ([parity.md](parity.md), "The Metal watch"). No commit is at fault, so the run stays green, but it hasn't shown that the game draws in Lota as in LÖVE, so it releases nothing. On the run's page:

- an annotation warns that the runner's GPU hung,
- the summary of the job **Gate** lists each game that wasn't compared,
- the job **Every game compared with LÖVE** is skipped. When the changelog lists something new, the summary of the job **Release** says that the skipped job did not pass, so nothing is released.

The next run on trunk that compares every game releases what this one held. To release sooner, or for the tag `v1.0.0`, which no later run releases, run all of the run's jobs again. Rerunning **Release** alone releases nothing, since the gate's skip still stands.

## After a release

Two commits follow on trunk, both by `github-actions[bot]`:

- **`chore: record v0.4.0 in the changelog`** is Cutter's. It moves the release's entries out of `[Unreleased]` into a dated section, and leaves those added since the released commit. Nobody writes or edits a dated section by hand. If Cutter can't push it, a later run on trunk does.
- **`chore: pin v0.4.0's phone engines`** comes from the job **Pin the phone engines**, which writes the checksums of the release's engines and extensions into `ext/lota/phone/engines.txt`. When that job fails, the release stands and the run stays green, but a phone build from a clone fetches the release before's engines, if their files are the same, and otherwise asks for a build from source. Pin them by hand, then commit the file and push it:

  ```sh
  gh release download v0.4.0 --repo setdef/Lota --pattern SHA256SUMS --dir tmp
  bundle exec rake "phone:engine:pin[tmp/SHA256SUMS,v0.4.0]"
  ```

A release's own tag pins an earlier release's engines, which a phone build at that tag fetches only if they were built from the same engine files, and otherwise asks for a build from source.

## When a release stops

When a job fails, nothing is tagged or published, and the next passing run releases the same changes with whatever trunk has added since. When a run passes and releases nothing, the summary of its job **Release** says why.

What no later run puts right, Cutter files as an issue in this repository, labeled `cutter`. It says what happened and what to do, and Cutter closes it once a run finds the problem gone, so put the cause right and leave the issue open. Keep its label and its first line, which Cutter finds it by.

## Building a release's files from a branch

To see every file a release would publish, without releasing anything, start CI by hand on a branch that isn't trunk:

```sh
gh workflow run ci.yml --ref BRANCH
```

The run's artifact `release` holds the files. They carry the version 0.0.1, which no release has, since Cutter names a version only for a commit it may release. Only a run for trunk, a `release/` branch, or the tag `v1.0.0` starts the job **Release**.

## Installing a release

No gem server carries Lota's gems yet. Download your platform's gem from the release and check it:

```sh
gh release download v0.4.0 --repo setdef/Lota --pattern 'lota-0.4.0-arm64-darwin.gem' --pattern SHA256SUMS
shasum -a 256 --check --ignore-missing SHA256SUMS
gem install --local lota-0.4.0-arm64-darwin.gem
```

On Windows, with the Outfit Ruby the release was built on ([Making a game on Windows](../guide/windows.md#get-lotas-ruby)), take `x64-mingw-ucrt` or `aarch64-mingw-ucrt`, whichever `ruby -e 'puts Gem::Platform.local'` prints, and compare PowerShell's `Get-FileHash` of the gem with its line in SHA256SUMS.

A project with a Gemfile vendors the gems instead. Put the gem for each platform the project runs on in its `vendor/cache`, ask for the version, and install from there. Bundler locks every platform it finds a gem for in `vendor/cache`.

```ruby
# Gemfile
gem "lota", "0.4.0"
```

```sh
bundle install --local
```
