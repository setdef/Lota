<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Releasing Lota

A developer installs Lota as a gem that has Lota's app and its Ruby in it, so each platform has one of its own ([packaging.md](design/packaging.md), "Lota is an app"). Building those gems by hand on five machines, and checking each one, is slow and easy to get wrong. A release that waits for someone to remember it waits too long, and one that waits for trunk to stand still never comes. So nobody makes a release: when a push to trunk leaves something new in [CHANGELOG.md](../../CHANGELOG.md), [Cutter](https://github.com/setdef/Cutter) commits the next version, CI tests and builds that commit, and Cutter tags it and publishes the files that run built, however far trunk has moved on since, and then pushes the gems among them to RubyGems.org ([RubyGems.org](#rubygemsorg)). To release a change, land it with its changelog entry.

Every setdef project releases this way, and Cutter's documentation describes it: [Release a version](https://github.com/setdef/Cutter/blob/v3.6.1/docs/how-to/release.md) has the steps, [Why Cutter releases the way it does](https://github.com/setdef/Cutter/blob/v3.6.1/docs/explanation/releases.md) the reasons, and [Release](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/release.md) each thing a run does. This page has what is Lota's alone.

`.github/workflows/ci.yml` calls Cutter's workflows by the SHA of a release's commit, and `mise.toml` pins the same release's command line. To move to a newer one, change these together, and run `mise lock` ([development.md](development.md), "Moving Ruby's pin"):

- every `setdef/Cutter` line in `.github/workflows`,
- the schema's address in `.config/cutter.yml`,
- the version in `mise.toml`,
- the links to Cutter's documentation in `doc/contributors`.

## Who releases

Whoever lands a changelog entry on trunk, people and agents alike, before 1.0.0 and after it. 1.0.0 itself is the maintainer's: Cutter never picks it, and GitHub lets only an admin of the repository create its tag ([1.0.0](#100)).

Nobody publishes by hand. Bundler's `rake release` task would tag the commit and push a gem built on your computer, which no run has tested, so the Rakefile makes it refuse, along with the tasks it runs.

## The version

Cutter works out each version from what `[Unreleased]` lists ([How Cutter picks a version](https://github.com/setdef/Cutter/blob/v3.6.1/docs/explanation/versions.md)), and writes it in `lib/lota/version.rb` and `Gemfile.lock`, in the commit that it tags. So `Lota::VERSION` in a clone is the last release's version, or the version that CI is testing.

A breaking change needs an entry that starts with `**Breaking:**`, or one under `### Removed`. The entry is easy to forget, or to write without the mark, so `rake api:check` looks for it, in the pre-push hook, in each push's quick gate, and in the full run. It compares the API that `sig/` declares under `Lota`, but for `sig/_internal/`, which declares what no game can reach, with the API at the last release's tag (`tasks/api_diff.rb`). Each method, attribute, constant, class, module, or type that was removed or changed needs a breaking entry that has its name. The entry may stand under `[Unreleased]`, or under the heading of a version that CI is testing. The check fails when one is left, and prints each that is, as it was and as it is now.

A method counts as changed when one of its old overloads has no new overload that takes every call the old one took and returns nothing it did not promise. A wider parameter, a new optional parameter, or a narrower return keeps it; so does a type alias or a subclass that covers the old type. Anything else counts as changed, so the check errs toward asking.

Answer it in one of three ways:

- **Mark the break.** Write the name in the **Breaking:** entry, in backticks, with its class or module: `` `Lota::Audio.pause` ``. When an entry has several names, the class or module is needed once, as in `` `Lota::Audio.stop` and `pause` ``. An entry for a class or module that is gone covers what was in it.
- **Restore the API,** or its signature, if you didn't mean to change it.
- **Say that no game can break,** as when only Lota calls the method, or a signature now states what the method always took. Add a trailer to the commit, with the names as the check prints them and the reason:

  ```
  Not-breaking: Lota::Native::Mesh#set_vertex, Lota::Variant::token (only Lota uses them)
  ```

The check reads the trailers of every commit since the last release's tag, so a trailer in a later commit counts too, and none outlives the release. An entry or a trailer covers its names until then: when you break the same method in another way, edit its entry.

A changelog that Cutter can't read, or a job that doesn't check out Cutter's commit, stops every release, so the pre-push hook and both gates run `rake lint:cutter`, which runs [`cutter lint`](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/cli.md#cutter-lint) ([development.md](development.md)).

> [!WARNING]
> After you rebase, look where your changelog entry went. When Cutter has dated a section meanwhile, Git can leave your entry in it without a conflict: [An entry in the wrong place](https://github.com/setdef/Cutter/blob/v3.6.1/docs/explanation/versions.md#an-entry-in-the-wrong-place).

## 1.0.0

1.0.0 freezes Lota's API, so it ships only on the Ruby it will live on, Ruby 4.1.0, and on Fledge's runtimes built on it, as the maintainer decided on 2026-11-09 ([packaging.md](design/packaging.md), "Platform gems"). From 1.0.0 on, `rake release:ruby` refuses a commit unless it pins a released Ruby, not a preview such as `4.1.0-preview2` or a release candidate. It reads the Ruby's version from the names of the downloads in the commit's `mise.lock`, and refuses when they name none, or more than one (`tasks/release_ruby.rb`). The pre-push hook runs it when a push changes the version or `mise.lock`, and CI's job **Public API** runs it on every commit, so a commit it refuses can't release.

1.0.0 does not wait for LÖVE 12.0. `vendor/love` pins a commit of LÖVE's `main` branch, where 12.0 is developed, and 12.0 has no release date, so the maintainer decided on 2026-11-12 that 1.0.0 ships on the pinned commit. A move of the pin after that is a change like any other: the API check marks what LÖVE renamed or removed as breaking, so it ships in a major release, and what LÖVE added ships in a minor one.

To release it, follow Cutter's [Release 1.0.0](https://github.com/setdef/Cutter/blob/v3.6.1/docs/how-to/release-1.0.md). Before you tag the commit, check it:

```sh
bundle exec rake release:ruby
cutter lint --places
```

The first prints the version that the commit states and whether its Ruby may ship in it. The second lists each place that states the version, and each has to say 1.0.0. Neither tags or pushes anything, so you can mend the commit and check it again.

> [!WARNING]
> GitHub refuses to move or delete `v1.0.0` in this repository, by two rulesets, **Release tags** and **Release 1.0.0**, and Cutter releases nothing else from trunk while `v1.0.0` is there without its release. So the steps for [taking 1.0.0 back](https://github.com/setdef/Cutter/blob/v3.6.1/docs/how-to/release-1.0.md#if-100-doesnt-come-out) work here only once an admin has let `v1.0.0` out of both.

## What a release carries

Each run of CI builds every file of a release, whether or not it releases one, so a change that breaks one of them fails its own run.

**The gems** are those of Lota's app, which developers install, and never the library gems that they're built from, which have the same file names ([packaging.md](design/packaging.md), "One name, two gems"). They state the release's version, and their changelog lists its changes under a dated heading, since they are built from Cutter's commit. So does a phone app built from a clone at the release's tag ([the phone guide](../guide/phones.md)).

**The phone engines** are LÖVE's engine and its libraries, built for each iOS slice and Android ABI by `.github/workflows/phone-engine.yml` from the commit being released, so a phone build can fetch them instead of compiling LÖVE ([the phone guide](../guide/phones.md), "Prebuilt engines"). A phone build fetches only the bytes `ext/lota/phone/engines.txt` pins, by release and checksum, and those checksums exist only once the engines are built, from a commit that is already made. So a release's commit and its precompiled gems pin an earlier release's engines. Two things pin the release's own. **The source gem**, `lota-0.4.0.gem`, is built by the job that gathers the release's files, once the engines exist, with `ext/lota/phone/engines.txt` written into the working tree for this release, uncommitted (`rake "release:source[DIR]"`). On a desktop that Lota has no build for, its install stops and lists the platforms that it has builds for; a phone build, which takes a gem's plain `ruby` build, fetches this release's engines from it, with no clone of Lota. And CI pins them on trunk once the release is out ([After a release](#after-a-release)), so a clone of trunk fetches the newest release's engines.

**The phone extensions** are Lota's extension, built by the same workflow for each iOS slice and Android ABI against those engines, inside a real phone project on the phone Ruby of the Fledge Lota pins (`.github/phones/extension_build.sh`), so a phone build fetches it too and compiles only its three-line entry point. They are pinned beside the engines, in the same file and in the same two places. Each records the files it was built from and the Ruby it was built for, so a gem whose own files differ, as a clone of trunk does between releases, compiles its extension against the prebuilt engine instead, and a phone Ruby of another ABI is refused ([the phone guide](../guide/phones.md), "Prebuilt engines").

**The apps** are Lota's app, which plays a `.lota` as LÖVE's app plays a `.love`, and the fuser, which makes a `.lota` into an app of its own ([packaging.md](design/packaging.md), "A game in one file"), for each desktop, as a LÖVE release publishes LÖVE's app. Each comes as the archive a person unpacks, and on macOS and Windows the installer Fledge writes beside it, a disk image or a setup program. The fuse workflow builds them in the same run as `rake player` and `rake fuser` do, from the gems that run built, and runs each before the release job takes them (`rake "release:apps[DIR,FROM,PLATFORM...]"`). Each carries the release's version as its own, as LÖVE's app carries LÖVE's. GitHub stores an asset whose name has a space under another name, so the fuser's files are published with a period for the space, as `Lota.Fuser-arm64-darwin.dmg`, the name SHA256SUMS lists.

## Before anything is published

Every job of the run has to pass. Cutter holds the release when one failed, and when GitHub skipped one, so to leave work out of a run, put the condition on the job's steps: [Leave out work that a change doesn't need](https://github.com/setdef/Cutter/blob/v3.6.1/docs/how-to/leave-out-work.md).

Each platform's gate, or on Windows its build job, builds a gem and records its SHA-256. Its delivery job checks that SHA-256, installs the gem into an empty `GEM_HOME` on a runner that did not build it, runs Lövetest from it, and checks the SHA-256 again ([ci.md](ci.md), "The gem's checks"). That is the library gem. The fuse workflow builds the gem of Lota's app from it, installs that one on a runner with Ruby 3.4 and no Ruby 4.1, runs games with it, and uploads the gem it verified.

Windows has no gate. Its build job builds the engine with MinGW, runs the Windows checks, builds the gem, and then runs Lota's tests, Lövetest's among them, on Mesa's software OpenGL, as LÖVE's own Windows CI runs Lövetest. A runner has no GPU and no audio device, so only a Windows PC proves that a gem draws on a GPU, takes real input, and plays through a real audio device ([windows.md](windows.md)).

The same run checks the phone route, the iOS kit, both as Lota's CI and as a game's CI call it, and the fuser on every platform, with the gems the run built, and builds the four phone engines and the four phone extensions, each kind with its SHA256SUMS (the job **Phone engines**), the extensions inside a `fledge build` whose second build, from both kinds of bundle, must compile none of Lota. The phone route builds its engine from source, so nothing in the run builds a phone app from the engines it publishes; `phone-engine-match.yml`, run by hand, builds them again on other runners, checks they are the same bytes, and checks that a phone build from them matches one from source.

The job **Release files** then gathers what the release publishes in one artifact, `release`, and fails when:

- there is not exactly one verified gem of the commit's version for each platform, or a gem's name, specification, or SHA-256 disagrees with the one that the fuse workflow verified, or it is the library gem and not the gem of Lota's app,
- the phone engines are not one for each target with the SHA256SUMS their job wrote, or one is not the bytes that SHA256SUMS names (`rake "release:engines[DIR,FROM]"`), and the same for the phone extensions (`rake "release:extensions[DIR,FROM]"`),
- the source gem it builds is not lota of that version for every platform, does not carry the pin of this release's engines and extensions, or installs on that job's runner instead of stopping with the message that lists Lota's platforms,
- a platform has no artifact of Lota's app or of the fuser, or one holds anything but the archive and the installer Fledge writes for it and the lockfile it was built from, or the release already holds one of their files (`rake "release:apps[DIR,FROM,PLATFORM...]"`).

Cutter tags the commit, writes a SHA256SUMS of the artifact's files, and publishes them:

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

The fuser's files follow the app's, platform by platform. Each app's archive is about as large as a fused game's, some 58 MB on Linux, so the apps add about a gigabyte. The gems are about 50 MB each.

No workflow stores a token of anyone's, and nothing stores a key for RubyGems.org ([RubyGems.org](#rubygemsorg)). Cutter uses the token GitHub gives the run, and where GitHub refuses that one, setdef's GitHub App: GitHub won't let a run tag a commit whose workflow files differ from trunk's newest, and a push may change one while a run goes on. The App's ID is the variable `RELEASE_APP_ID` ([A GitHub App](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/github-app.md)). Its key is the secret `RELEASE_APP_PRIVATE_KEY` of the environment `release`, which only runs for trunk, a `release/` branch, or a version's tag may use.

### A run that didn't compare every game

The GPU of a macOS runner can hang under LÖVE and Lota alike, and a parity test then has nothing to compare Lota with, so it is skipped ([parity.md](parity.md), "The Metal watch"). No commit is at fault, so the run stays green, but it hasn't shown that the game draws in Lota as in LÖVE, so it releases nothing. On the run's page:

- an annotation warns that the runner's GPU hung,
- the summary of the job **Gate** lists each game that wasn't compared, and says what to do,
- the job **Every game compared with LÖVE** is skipped, and when a version was on its way, the summary of the job **Release** says that this kept it from coming out.

Cutter's build cop then takes back the commit that Cutter made for the version, and Cutter files an issue that names the skipped job. Both are [what Cutter does for any skipped job](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/release.md#when-a-version-doesnt-come-out), so change nothing in the workflow for it. The next push to trunk releases what waited, if its run compares every game.

No later run releases the tag `v1.0.0`. For that one, run all of the tag's run again. Rerunning **Release** alone releases nothing, since the gate's skip still stands.

## RubyGems.org

CI's job **RubyGems.org** runs after each release, and pushes the release's gems, which it takes from the GitHub release: [The RubyGems.org job](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/rubygems.md) says how. RubyGems.org trusts that job by [trusted publishing](https://guides.rubygems.org/trusted-publishing/): the repository, Cutter's `rubygems.yml`, and the environment `rubygems`, which only runs for trunk, a `release/` branch, or a version's tag may use. The source gem goes last, and only once every platform's gem is there, since RubyGems installs it wherever a version has no gem for the computer.

[`cutter connect rubygems`](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/cli.md#rubygemsorg), which an admin of the repository runs, adds that trust and makes the environment. It also pushes each gem of the newest release that RubyGems.org lacks. After a rename of the repository or the environment, it has to run again.

A release stands on GitHub when RubyGems.org can't be reached or refuses a gem. The job stays green, and Cutter files an issue, labeled `cutter`, that says why and what to do: [What a run says](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/rubygems.md#what-a-run-says). When the reason is [RubyGems.org's limit on pushes](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/rubygems.md#rubygemsorgs-limit-on-pushes), the build cop runs the job again, for up to 2 days after the release, until every gem is there. For any other reason, put it right and run the job again yourself.

## After a release

The job **Pin the phone engines** writes the checksums of the release's engines and extensions into `ext/lota/phone/engines.txt` on trunk, in a commit titled `chore: pin v0.4.0's phone engines`. When it fails, the release stands and the run stays green, but a phone build from a clone fetches the release before's engines, if their files are the same, and otherwise asks for a build from source. Pin them by hand, then commit the file and push it:

```sh
gh release download v0.4.0 --repo setdef/Lota --pattern SHA256SUMS --dir tmp
bundle exec rake "phone:engine:pin[tmp/SHA256SUMS,v0.4.0]"
```

A release's own tag pins an earlier release's engines, which a phone build at that tag fetches only if they were built from the same engine files, and otherwise asks for a build from source.

## When a release stops

The summary of the run's job **Release** says why. When the run has ended, Cutter's build cop takes back the commit that has the version's number and heading, and the changes go out with a later version: [When a version doesn't come out](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/release.md#when-a-version-doesnt-come-out). To stop a release yourself, follow [Stop a release](https://github.com/setdef/Cutter/blob/v3.6.1/docs/how-to/stop-a-release.md).

What no later run puts right, Cutter files as an issue in this repository, labeled `cutter`: [Issues](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/issues.md) says what to do about each.

## Building a release's files from a branch

To see every file a release would publish, without releasing anything, start CI by hand on a branch that isn't trunk, and download the artifact `release` once the run has passed:

```sh
gh workflow run ci.yml --ref BRANCH
gh run download RUN_ID --name release
```

The files carry the version that the branch states, which is the last release's, so don't hand them out as that release.

## Installing a release

`gem install lota -v 0.4.0` takes a release from RubyGems.org. To install the file of a GitHub release, such as one whose push failed, download your platform's gem and check it:

```sh
gh release download v0.4.0 --repo setdef/Lota --pattern 'lota-0.4.0-arm64-darwin.gem' --pattern SHA256SUMS
shasum -a 256 --check --ignore-missing SHA256SUMS
gem install --local lota-0.4.0-arm64-darwin.gem
```

On Windows, take `x64-mingw-ucrt` or `aarch64-mingw-ucrt`, whichever `ruby -e 'puts Gem::Platform.local'` prints, and compare PowerShell's `Get-FileHash` of the gem with its line in SHA256SUMS.

Any Ruby whose RubyGems is 3.2.3 or later installs it.
