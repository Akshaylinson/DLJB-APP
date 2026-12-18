# Building Invo for Linux, Android and Windows

Use the same Flutter source for all three platforms. Run commands from the project folder containing `pubspec.yaml`. The desktop examples target x64.

| Target | Build machine | Command | What to deliver |
| --- | --- | --- | --- |
| Linux | Linux | `flutter build linux --release` | The entire `build/linux/x64/release/bundle/` folder |
| Android phone | Linux or Windows | `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` |
| Google Play | Linux or Windows | `flutter build appbundle --release` | A signed `build/app/outputs/bundle/release/app-release.aab` |
| Windows | Windows PC, VM or hosted Windows runner | `flutter build windows --release` | The entire `build/windows/x64/runner/Release/` folder |

**Android signing matters.** This checkout signs release builds with a debug key. Use those builds for testing only. Set up [release signing](#android-release-signing) before giving an APK to clients or uploading an app bundle.

## Prepare each build machine

Install [Flutter](https://docs.flutter.dev/install) and Git. The development environment uses Flutter 3.47.0 with Dart 3.13.0. The project requires Dart `^3.13.0`. Keep `pubspec.lock` with the source. On another computer, use a fresh checkout of the same revision and regenerate dependencies there.

```sh
flutter --version
flutter doctor -v
flutter pub get
flutter test
```

Resolve errors for the target you are building. Allow internet access for first-time dependency downloads. Build one target at a time. The current version in `pubspec.yaml` is `1.0.0+1`. Increment the build number after the plus sign for each Android release, for example `1.0.1+2`.

## Linux desktop

On a fresh Ubuntu machine, install the [Linux build tools](https://docs.flutter.dev/platform-integration/linux/setup) and the development library for secure storage.

```bash
sudo apt update
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev libsecret-1-dev
```

Build, package and launch from the project root.

```bash
flutter build linux --release
tar -czf build/Invo-linux-x64.tar.gz -C build/linux/x64/release bundle
./build/linux/x64/release/bundle/dljb_app
```

On the receiving Linux desktop, extract the archive and run `./bundle/dljb_app`. Keep `lib/` and `data/` beside the executable. Test on the oldest distribution you support. If libraries are missing, check `ldd bundle/dljb_app` and the libraries under `bundle/lib/`. Use a desktop session with an unlocked Secret Service keyring for secure storage.

## Android phone

1. Install Android Studio and use SDK Manager to install the SDK platform, Build-Tools, Platform-Tools and Command-line Tools. This project targets Java 17. Check the Java path with `flutter doctor -v`.
2. Run `flutter doctor --android-licenses` and review the prompts yourself. Run `flutter doctor -v` again. See [Flutter Android setup](https://docs.flutter.dev/platform-integration/android/setup) if the toolchain is missing.
3. Build a universal APK for direct installation.

```bash
flutter build apk --release
```

Copy `build/app/outputs/flutter-apk/app-release.apk` to your phone and open it to install. Alternatively, enable USB debugging on your test phone, connect it, approve the computer and run these commands on Linux using the SDK's own adb.

```bash
"$HOME/Android/Sdk/platform-tools/adb" devices
"$HOME/Android/Sdk/platform-tools/adb" install -r build/app/outputs/flutter-apk/app-release.apk
```

If you see a signature mismatch, check which key signed the installed app. **Back up and verify your invoices before uninstalling or clearing app data.** Removing the app can erase its local database. The application ID is `com.dljb.dljb_app`.

### Android release signing

1. If the app has already been distributed, locate its original signing credentials. For a new release, follow [Flutter's Android signing guide](https://docs.flutter.dev/deployment/android#sign-the-app) to generate and back up the keystore outside the repository.
2. Put the keystore path, alias and passwords in `android/key.properties`. Keep the file and keystore private.
3. Follow the Kotlin DSL instructions in that guide for `android/app/build.gradle.kts`. Load the properties, create the release signing configuration and replace the debug signing assignment with `signingConfig = signingConfigs.getByName("release")`. Creating the properties file alone will not switch keys.
4. Rebuild the APK and verify the certificate with the installed SDK Build-Tools. Adjust the version directory if needed.

```bash
flutter build apk --release
"$HOME/Android/Sdk/build-tools/36.0.0/apksigner" verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

Compare the SHA-256 fingerprint with your intended signing certificate. For Google Play, run `flutter build appbundle --release` after configuring the upload key. Use the APK for direct installation.

## Windows desktop

Use a Windows machine or Windows VM from your Linux desktop. Install Flutter, Git and Visual Studio with the **Desktop development with C++** workload, including MSVC, CMake and the Windows SDK. Follow [Flutter's Windows setup](https://docs.flutter.dev/platform-integration/windows/setup). Enable Developer Mode if Flutter reports a symlink error.

After the preparation steps above, open PowerShell in the project root.

```powershell
flutter build windows --release
$releaseDir = "build\windows\x64\runner\Release"
Compress-Archive -Path "$releaseDir\*" -DestinationPath "build\Invo-windows-x64.zip" -Force
& "$releaseDir\dljb_app.exe"
```

Extract the ZIP before launching `dljb_app.exe`. Keep the DLLs and `data` folder alongside it. Test on a second Windows PC with the appropriate Visual C++ runtime installed. For installer or Store packaging, see [Windows distribution](https://docs.flutter.dev/deployment/windows).

## Check before delivery

Use sample data in a separate test account. Save a bill, restart Invo, reopen it and preview both Classic and Modern. Check printing and PDF output on each target. For optional Sheets sync, follow the [Sheets setup guide](google_sheets/README.md) using a test spreadsheet. The build packages do not transfer your local invoices or device settings.

Copy deliverables outside `build/` before running `flutter clean`, which removes generated outputs.
