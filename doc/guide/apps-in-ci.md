<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Making Apps in CI

A CI service has computers of every system, so it can make your game's apps for the systems that you don't have, the same way each time. This guide sets up GitHub Actions to make an app for every desktop platform from a tag, signs them when you have certificates, and shows what to change for your game.

Your game is in a Git repository on GitHub. The job runs the Lota Fuser's program, which it downloads from Lota's release, so the runner needs neither Ruby nor Lota. [The command line](command-line.md#the-fusers-program) lists the program's options, and [Files and folders](files.md#what-the-fuser-writes) what it writes. If your game isn't on GitHub, the same steps work on any CI service that has a runner for each system.

For iPhone and iPad, [another workflow](ios-kit.md) builds an Xcode project.

## Add the workflow

Save this as `.github/workflows/apps.yml`:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```yaml
name: Apps

on:
  push:
    tags: ["v*"]
  workflow_dispatch:

permissions:
  contents: read

jobs:
  app:
    name: App for ${{ matrix.platform }}
    strategy:
      fail-fast: false
      matrix:
        include:
          - { runner: macos-26, platform: arm64-darwin, archive: tar.gz }
          - { runner: ubuntu-24.04, platform: x86_64-linux, archive: tar.gz }
          - { runner: ubuntu-24.04-arm, platform: aarch64-linux, archive: tar.gz }
          - { runner: windows-2025, platform: x64-mingw-ucrt, archive: zip }
          - { runner: windows-11-arm, platform: aarch64-mingw-ucrt, archive: zip }
    runs-on: ${{ matrix.runner }}
    timeout-minutes: 45
    env:
      NAME: "Sample Game"
      IDENTIFIER: com.example.SampleGame
      APP_VERSION: "1.0.0"
      HAS_APPLE_CERTIFICATE: ${{ secrets.MACOS_CERTIFICATE != '' }}
      HAS_WINDOWS_CERTIFICATE: ${{ secrets.WINDOWS_CERTIFICATE != '' }}
    defaults:
      run:
        shell: bash
    steps:
      - uses: actions/checkout@v7

      - name: Download the fuser and check it
        run: |
          archive="Lota.Fuser-${{ matrix.platform }}.${{ matrix.archive }}"
          release="https://github.com/setdef/Lota/releases/latest/download"
          curl --fail --location --silent --show-error --retry 5 --max-time 600 \
            --remote-name "$release/$archive" --remote-name "$release/SHA256SUMS"
          grep "  $archive\$" SHA256SUMS | sha256sum --check -
          if [ "$RUNNER_OS" = Windows ]; then unzip -q "$archive"; else tar -xzf "$archive"; fi

      # The .lota holds what you committed in game/, byte for byte.
      - name: Zip the game
        run: git -c core.autocrlf=false archive --format=zip --output="$NAME.lota" HEAD:game

      - name: Import the Developer ID and the notary key
        if: runner.os == 'macOS' && env.HAS_APPLE_CERTIFICATE == 'true'
        env:
          CERTIFICATE: ${{ secrets.MACOS_CERTIFICATE }}
          CERTIFICATE_PASSWORD: ${{ secrets.MACOS_CERTIFICATE_PASSWORD }}
          NOTARY_KEY: ${{ secrets.NOTARY_KEY }}
          NOTARY_KEY_ID: ${{ secrets.NOTARY_KEY_ID }}
          NOTARY_ISSUER: ${{ secrets.NOTARY_ISSUER }}
        run: |
          keychain="$RUNNER_TEMP/signing.keychain-db"
          password=$(openssl rand -hex 24)
          printf '%s' "$CERTIFICATE" | base64 --decode > "$RUNNER_TEMP/certificate.p12"
          # security reads these from standard input, so no password is an
          # argument that another process could list.
          security -i <<KEYCHAIN
          create-keychain -p $password "$keychain"
          set-keychain-settings -lut 21600 "$keychain"
          unlock-keychain -p $password "$keychain"
          import "$RUNNER_TEMP/certificate.p12" -k "$keychain" -P "$CERTIFICATE_PASSWORD" -T /usr/bin/codesign
          set-key-partition-list -S apple-tool:,apple: -s -k $password "$keychain"
          list-keychains -d user -s "$keychain" login.keychain-db
          default-keychain -s "$keychain"
          KEYCHAIN
          rm "$RUNNER_TEMP/certificate.p12"
          identity=$(security find-identity -p codesigning "$keychain" |
            sed -n 's/.*"\(Developer ID Application: .*\)".*/\1/p' | head -n 1)
          [ -n "$identity" ] || { echo "the certificate holds no Developer ID Application identity" >&2; exit 1; }
          echo "IDENTITY=$identity" >> "$GITHUB_ENV"

          printf '%s\n' "$NOTARY_KEY" > "$RUNNER_TEMP/notary.p8"
          xcrun notarytool store-credentials notary --key "$RUNNER_TEMP/notary.p8" \
            --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER"
          rm "$RUNNER_TEMP/notary.p8"
          echo "NOTARY_PROFILE=notary" >> "$GITHUB_ENV"

      - name: Import the code-signing certificate
        if: runner.os == 'Windows' && env.HAS_WINDOWS_CERTIFICATE == 'true'
        shell: pwsh
        env:
          CERTIFICATE: ${{ secrets.WINDOWS_CERTIFICATE }}
          CERTIFICATE_PASSWORD: ${{ secrets.WINDOWS_CERTIFICATE_PASSWORD }}
        run: |
          $file = Join-Path $env:RUNNER_TEMP 'certificate.pfx'
          [IO.File]::WriteAllBytes($file, [Convert]::FromBase64String($env:CERTIFICATE))
          $password = ConvertTo-SecureString $env:CERTIFICATE_PASSWORD -AsPlainText -Force
          $certificate = Import-PfxCertificate -FilePath $file -CertStoreLocation Cert:\CurrentUser\My -Password $password
          Remove-Item $file
          "IDENTITY=$($certificate.Thumbprint)" >> $env:GITHUB_ENV

      - name: Make the app
        run: |
          folder="Lota Fuser-${{ matrix.platform }}"
          case "$RUNNER_OS" in
            macOS) fuser="$folder/Lota Fuser.app/Contents/MacOS/Lota Fuser" ;;
            Windows) fuser="$folder/Lota Fuser.exe" ;;
            *) fuser="$folder/Lota Fuser" ;;
          esac
          # An earlier fuser ignores the options or writes no Windows setup
          # program, so stop rather than ship less than you asked for.
          usage=$("$fuser" --build 2>&1 || true)
          case "$usage" in
            *"a setup program on Windows"*) ;;
            *) echo "this release's fuser doesn't write every installer; use a later release of Lota" >&2; exit 1 ;;
          esac
          options=(--identifier "$IDENTIFIER" --app-version "$APP_VERSION")
          [ -z "${IDENTITY:-}" ] || options+=(--sign "$IDENTITY")
          [ -z "${NOTARY_PROFILE:-}" ] || options+=(--notarize "$NOTARY_PROFILE")
          "$fuser" --build "$NAME.lota" dist "${options[@]}"

      # The app loads its code, and opens no window.
      - name: Check the app
        run: |
          app="dist/$NAME-${{ matrix.platform }}"
          case "$RUNNER_OS" in
            macOS) program="$app/$NAME.app/Contents/MacOS/$NAME" ;;
            Windows) program="$app/$NAME.exe" ;;
            *) program="$app/$NAME" ;;
          esac
          status=0
          "$program" --lota-check > check.txt 2>&1 || status=$?
          cat check.txt
          exit "$status"

      - uses: actions/upload-artifact@v7
        with:
          name: app-${{ matrix.platform }}
          # dist holds the unpacked app too; keep what people download.
          path: |
            dist/*.tar.gz
            dist/*.zip
            dist/*-setup.exe
            dist/*.dmg
            dist/*.deb
          if-no-files-found: error
```
<!-- SPDX-SnippetEnd -->

## Fit it to your game

- **`NAME`** is your game's `t.window.title`, or its `t.title` if it has no window title. The fuser names the app for that, and the job looks for the app by that name.
- **`IDENTIFIER`** is a name for your game that nobody else uses, under a domain of yours, turned around: `com.example.SampleGame` for `example.com`. Choose it before your first release, and keep it. Windows and Debian know an installed app by its identifier, and take a second game under the same one for another version of the first.
- **`APP_VERSION`** is the version that this build gets.
- **`HEAD:game`** is the folder that your game is in. If `main.rb` is at the top of your repository, write `HEAD` alone.
- **An icon** needs one more option, `--icon icons/icon`, in the step that makes the app. [The icon's files](files.md#icons) are in your game.

## Leave files out of the app

The app has every file that you committed in the game's folder. To leave out tests, notes, or the files that you draw in, list them in a `.gitattributes` in that folder:

```text
# game/.gitattributes
test/ export-ignore
*.psd export-ignore
.gitattributes export-ignore
```

`git archive`, which the job packs the game with, skips whatever has `export-ignore`. Commit the file, and look at what's left:

```sh
git archive --format=tar HEAD:game | tar -t
```

## Run it

Push a tag, such as `v1.0.0`, or start the workflow from your repository's Actions tab. When it's done, the run's page has an artifact for each platform, with its installer and its archive. [Hand them out](sharing.md#give-it-to-your-players) as you would your own.

The last step but one starts each app with `--lota-check`, which loads your game's code and its gems without a window. A failure there says what the app lacks. [Checking an app without a window](sharing.md#checking-an-app-without-a-window) explains it.

## Sign the apps

macOS and Windows warn people who download an app that isn't signed. The job signs each app when your repository has these secrets, and makes an unsigned one while it doesn't:

| Secret | What it holds |
| --- | --- |
| `MACOS_CERTIFICATE` | Your Developer ID Application certificate and its key, exported from Keychain Access as a `.p12`, in Base64 (`base64 -i certificate.p12`) |
| `MACOS_CERTIFICATE_PASSWORD` | The password that you exported it with, without quotation marks or backslashes |
| `NOTARY_KEY`, `NOTARY_KEY_ID`, `NOTARY_ISSUER` | An App Store Connect API key: the text of its `.p8` file, its key ID, and its issuer ID |
| `WINDOWS_CERTIFICATE` | Your code-signing certificate and its key, as a `.pfx` in Base64 |
| `WINDOWS_CERTIFICATE_PASSWORD` | The `.pfx`'s password |

If a signing service or a hardware token holds your Windows certificate, there's no file to import. Leave out the step that imports it, and add `--sign-command` to the options on Windows, with your service's command. The fuser runs it for each file, with the file's path in place of `%1`.

Linux doesn't check signatures, and the fuser refuses to sign an app there.

## Stay on one release of Lota

The job downloads Lota's newest release, so your next app can have a newer Lota than you tested with. To stay on one, put the release's tag in the address, such as `download/v0.10.0` in place of `latest/download`.

If your game has gems and its `Gemfile.lock` has Lota in it, the fuser takes only the version that's locked there, so stay on that release.

## When a job fails

- **"this release's fuser doesn't write every installer":** the fuser is from Lota 0.9 or earlier. Use a later release.
- **The job says that a gem is missing, or doesn't compile:** [A game with gems](sharing.md#a-game-with-gems) says what each message asks for. On GitHub's Windows runners, a gem that compiles needs MSYS2's compiler set up in a step before the fuser, with the environment variable `MSYS2_PATH` set to MSYS2's folder.
- **The upload has no app in it, on Windows:** a step runs the fuser in PowerShell, which doesn't wait for a program that has a window. Keep `shell: bash`.
