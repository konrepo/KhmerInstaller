 <div align="center">
  <img src="Screenshots/Icon.png" width="100" height="100" alt="KhmerInstaller Logo">

  <h1>KhmerInstaller</h1>

  <p>
    Sign and install iOS IPA packages on-device, or sign and install tvOS apps wirelessly on Apple TV, directly from your iPhone.
  </p>

  <p>
    <img src="https://img.shields.io/badge/Platform-iOS-blue" alt="iOS">
    <img src="https://img.shields.io/badge/Targets-iOS%20%7C%20tvOS-blue" alt="iOS and tvOS targets">
    <img src="https://img.shields.io/badge/iOS-18%2B-green" alt="iOS 18+">
    <img src="https://img.shields.io/badge/Installation-Wireless-brightgreen" alt="Wireless Installation">
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-GPL--3.0-orange" alt="GPL-3.0">
    </a>
    <a href="HOW-TO.md">
      <img src="https://img.shields.io/badge/How--To-Guide-blue" alt="How-To Guide">
    </a>
    <a href="https://ko-fi.com/thedevilz">
      <img src="https://img.shields.io/badge/Ko--fi-Support-FF5E5B?logo=kofi&logoColor=white" alt="Support on Ko-fi">
    </a>
  </p>
</div>

## Features

### iOS

- Sign and install IPA files directly on your iPhone or iPad.
- Import and manage signing certificates and provisioning profiles.
- Browse third-party repositories and download applications.
- Automatically open the Sign tab after downloading an IPA.

### tvOS

- Pair with Apple TV wirelessly.
- Sign and install applications directly from your iPhone or iPad.
- Built-in App Library and support for custom repositories.
- Installation progress, cancellation, and platform validation.
- Optional extension removal before signing.

### Shared Features

- Separate iOS and tvOS signing configurations.
- Multi-profile and wildcard provisioning support.
- Preserve original bundle identifiers in supported signing workflows.
- Signing validation and error reporting.
- Automatic cleanup of temporary signing files.
- No computer required for supported signing and installation workflows after initial setup.

## Download

Download the latest unsigned IPA from [GitHub Releases](https://github.com/konrepo/KhmerInstaller/releases).

| Version | Build | Requirements      |
| ------- | ----- | ----------------- |
| 2.3     | 12    | iOS 18.0 or later |

**Note:** The IPA must be signed with your own compatible signing credentials before installation.

## Screenshots

The screenshots below show the existing tvOS/iOS workflow and may not reflect the latest interface.

<p align="center">
  <img src="Screenshots/Setup2.png" width="850" alt="KhmerInstaller Setup and Signing">
</p>


## Tested Devices & Compatibility

| Device            | Operating System | Status |
| ----------------- | ---------------- | ------ |
| iPhone 15 Pro Max | iOS 18+          | Tested |
| Apple TV 4K       | tvOS 27.0        | Tested |
| Apple TV HD       | tvOS 26.6        | Tested |

Other compatible devices may work but have not been officially tested.

## How-To Guide

For setup instructions, signing requirements, provisioning profiles, and installation guidance, see:

[**KhmerInstaller How-To Guide**](HOW-TO.md)

## Build from Source

### Requirements

- Mac with Xcode
- iPhone running iOS 18.0 or later
- Apple Developer account with required capabilities
- Compatible Apple TV for tvOS installation

### Build Instructions

1. Clone the repository:

   ```bash
   git clone https://github.com/konrepo/KhmerInstaller.git
   cd KhmerInstaller
   ```

2. Open `KunInstaller.xcodeproj` in Xcode.

3. Select the `KunInstaller` scheme and your iPhone.

4. Configure your Apple Developer Team and signing settings.

5. Configure the following Build Settings:

   - `APP_BUNDLE_ID` — Your unique application Bundle ID.
   - `APP_GROUP_ID` — Your registered App Group identifier.

6. Enable the required App Groups and Network Extension capabilities.

7. Configure matching provisioning profiles for both targets.

8. Build and run the application.

The Packet Tunnel Bundle ID is automatically derived from `APP_BUNDLE_ID`.

## Sources & Repositories

KhmerInstaller supports HTTPS repositories using the AltStore-style JSON format.

- Add, refresh, and remove custom repositories.
- Maintain separate repository lists for iOS and tvOS.
- Access the built-in tvOS App Library.
- Validate declared platform compatibility before downloading tvOS applications.

## Project Scope

- Native Swift implementation of Apple TV pairing and RemoteXPC communication.
- `pymobiledevice3` was used as a development reference and is not a runtime dependency.

## Third-Party Components

KhmerInstaller includes Zsign, Swift packages, and other third-party components.

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for attributions and applicable license terms.

## License

KhmerInstaller is licensed under the **GNU General Public License v3.0 (GPL-3.0)**.

See [LICENSE](LICENSE) for details.

## Support

KhmerInstaller is free and open-source. If you find it useful, consider supporting its development.

☕ [Support TheDevilz on Ko-fi](https://ko-fi.com/thedevilz)

## Disclaimer

KhmerInstaller is an independent community project and is not affiliated with, endorsed by, or sponsored by Apple Inc.

KhmerInstaller does not host, distribute, maintain, or endorse third-party applications or repositories. Users are responsible for the repositories they add and the applications they download or install.

Use only IPA files and signing credentials that you are authorized to use. Application compatibility depends on signing credentials, entitlements, and provisioning profiles.
