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
    <a href="https://ko-fi.com/thedevilz">
      <img src="https://img.shields.io/badge/Ko--fi-Support-FF5E5B?logo=kofi&logoColor=white" alt="Support on Ko-fi">
    </a>
  </p>
</div>

## Features

### iOS

- On-device IPA signing and installation.
- Import signing certificates and provisioning profiles.
- Add, refresh, and remove third-party repositories in the Sources tab.
- Download IPAs and open the Sign tab automatically.

### tvOS

- Wireless pairing and IPA installation on compatible Apple TV devices.
- Built-in App Library and user-added repositories in the Sources tab.
- IPA downloads with progress, cancellation, and platform validation.
- **Remove Extension** option to remove app extensions before signing when they are not needed.

### Shared Features

- Platform selector with separate certificate and repository management for iOS and tvOS.
- Multi-profile signing and wildcard provisioning support for compatible applications.
- Original bundle identifiers preserved during supported signing workflows.
- Signing credential and IPA validation, installation progress, and error reporting.
- Automatic cleanup of temporary signing files and failed or cancelled operations.
- No computer required for supported signing and installation workflows once KhmerInstaller is installed.

## Download

Download the unsigned IPA from [GitHub Releases](https://github.com/konrepo/KhmerInstaller/releases).

| Version | Build | Requirements |
|---|---|---|
| 2.3 | 12 | iOS 18.0 or later |

Sign the IPA using your own compatible credentials before installing it. See the signing instructions below.

## Screenshots

The screenshots below show the existing tvOS/iOS workflow and may not reflect the latest interface.

<p align="center">
  <img src="Screenshots/Setup2.png" width="850" alt="KhmerInstaller Setup and Signing">
</p>


## Tested Devices & Compatibility

| Device | Operating System | Status |
|---|---|---|
| iPhone 15 Pro Max | iOS 18+ | ✅ Tested |
| Apple TV 4K | tvOS 27.0 | ✅ Tested |
| Apple TV HD | tvOS 26.6 | ✅ Tested |

Other devices may work but have not been officially tested.

## Build from Source

### Requirements

- Mac with Xcode
- iPhone running iOS 18.0 or later
- Apple Developer account with the required capabilities
- Compatible Apple TV (for tvOS installation)

### Build Instructions

1. Clone the repository:

   ```bash
   git clone https://github.com/konrepo/KhmerInstaller.git
   cd KhmerInstaller
   ```

2. Open `KunInstaller.xcodeproj` in Xcode.
3. Select the `KunInstaller` scheme and your iPhone.
4. Under **Signing & Capabilities**, select your Apple Developer Team for both `KunInstaller` and `KunInstallerTunnel`.
5. Configure the following in **Build Settings**:
   - `APP_BUNDLE_ID` — Your unique application Bundle ID.
   - `APP_GROUP_ID` — Your registered App Group identifier.
6. Enable **Network Extension (Packet Tunnel)** and **App Groups** capabilities.
7. Ensure both targets have matching provisioning profiles and required entitlements.
8. Build and run KhmerInstaller on your iPhone.

The Packet Tunnel Bundle ID is automatically derived from `APP_BUNDLE_ID`. Both targets share the configured App Group.

## How-To Guide

KhmerInstaller requires two provisioning profiles for full functionality.

If you have an Apple Developer account and need help creating
the required App IDs, App Group, and provisioning profiles,
follow the guide below:

- [How to Create Provisioning Profiles](HOW-TO.md)


### Signing KhmerInstaller

When manually signing KhmerInstaller, the two targets require:

| Target | Provisioning Profile |
|---|---|
| Main iOS app | Main App profile |
| Packet Tunnel extension | Packet Tunnel profile |

**Required:**
- 1 `.p12` signing certificate and its password.
- 2 provisioning profiles, one for each target.

Both targets can use the same certificate. Provisioning profiles must match their respective Bundle IDs, entitlements, Apple Developer team, and shared App Group.

**Important:** The Packet Tunnel may fail to connect if its capabilities, entitlements, or provisioning configuration are incorrect, even if the app installs successfully.

### Sign KhmerInstaller IPA from Terminal

KhmerInstaller includes a macOS Terminal signing script for signing
the unsigned IPA without opening Xcode.

**Requirements:**

- macOS with Xcode Command Line Tools.
- One compatible Apple signing certificate.
- Two provisioning profiles:
  - Main iOS application profile.
  - Packet Tunnel extension profile.
- Both profiles must authorize the required Network Extension
  capability and a common App Group.

**Run:**

    bash Scripts/sign-ipa.sh

<p align="center">
  <img src="Screenshots/TerminalSigning.png" width="850" alt="KhmerInstaller Terminal IPA Signing Tool">
</p>

**Signing options:**

1. Import a `.p12` certificate into a temporary Keychain.
2. Use an existing macOS Keychain signing identity.

The script derives the Bundle IDs and shared App Group from the
provisioning profiles and signs the OpenSSL framework, Packet Tunnel
extension, and main application.

**Output:**

- `KhmerInstaller-Signed-P12.ipa`
- `KhmerInstaller-Signed-Keychain.ipa`

The original unsigned IPA is preserved.

**Important:** Use only authorized signing credentials.
Never upload certificates, private keys, or passwords to GitHub.

Signing and signature verification have been tested. Installation
and runtime behavior with other developer accounts remain unverified.

### Signing Third-Party IPAs

The credentials used to sign KhmerInstaller itself are separate from those imported for signing third-party applications. Use credentials appropriate for the target platform.

For broad compatibility, particularly on tvOS, a universal wildcard provisioning profile (`TEAMID.*`) is recommended where supported. Apps requiring specific entitlements, App Groups, or extensions may need additional matching explicit profiles.

A single compatible profile may cover multiple components when their identifiers and entitlements are authorized. The **Remove Extension** option can remove tvOS app extensions before signing, but disables their functionality, including Top Shelf. It does not resolve an incompatible main application profile.

## Installation

### iOS On-Device Installation

1. Select **iOS** in KhmerInstaller.
2. Import a compatible signing certificate and provisioning profile(s).
3. Import an IPA or download one from a repository in **Sources**.
4. Sign the IPA and follow the installation prompts.

### Wireless Apple TV Installation

1. Connect your iPhone and Apple TV to the same local network.
2. Select **tvOS** and pair KhmerInstaller with your Apple TV.
3. Import the signing certificate and required provisioning profile(s).
4. Select a compatible IPA from Files or **Sources**, then sign it.
5. Install the signed IPA wirelessly.

## Sources & Repositories

Both platforms support adding, refreshing, and removing HTTPS repositories using the supported AltStore-style JSON format. Repository lists are stored separately for iOS and tvOS. The tvOS Sources tab also retains the built-in App Library.

Mixed-platform repositories may list incompatible applications. tvOS downloads are checked for declared platform compatibility before signing.

## Project Scope

- Native Swift implementation of Apple TV pairing and RemoteXPC communication.
- `pymobiledevice3` was used as a development reference and is not a runtime dependency.

## Third-Party Components

KhmerInstaller includes Zsign, Swift packages, and other third-party components.

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and the accompanying license files for attributions and applicable license terms.

## License

KhmerInstaller is licensed under the **GNU General Public License v3.0 (GPL-3.0)**.

See [LICENSE](LICENSE) for details. Third-party components remain subject to their respective licenses.

## Support

KhmerInstaller is free and open-source. If you find it useful, consider supporting its development.

☕ [Support TheDevilz on Ko-fi](https://ko-fi.com/thedevilz)

## Disclaimer

KhmerInstaller is an independent community project and is not affiliated with, endorsed by, or sponsored by Apple Inc.

KhmerInstaller does not host, distribute, maintain, or endorse third-party applications or repositories. Users are responsible for the repositories they add and the applications they download or install. All rights belong to their respective developers.

Use only IPA files and signing credentials that you are authorized to use. Application compatibility depends on signing credentials, entitlements, and provisioning profiles.
