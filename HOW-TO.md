# How to Create Provisioning Profiles for KhmerInstaller

## Requirements

- Active Apple Developer Program membership
- Use explicit Bundle IDs when signing KhmerInstaller itself.
- 1 Apple Distribution `.p12` signing certificate and its password
- 1 provisioning profile for the main application
- 1 provisioning profile for the Packet Tunnel extension
- Your iPhone or iPad registered in your Apple Developer account

Log in to the [Apple Developer Portal](https://developer.apple.com/account/resources/).

**Note:** Replace `yourname` in the following examples with your own unique identifier.

---

## Part 1: Create Identifiers

### Step 1: Create an App Group

Navigate to **Identifiers → (+) → App Groups → Continue**.

- **Description:** `KhmerInstaller App Group`
- **Identifier:** `group.yourname.KhmerInstaller`

Click **Continue → Register**.

### Step 2: Create the Main App ID

Navigate to **Identifiers → (+) → App IDs → App → Continue**.

- **Description:** `KhmerInstaller`
- **Bundle ID Type:** Explicit
- **Bundle ID:** `com.yourname.KhmerInstaller`

Enable the following capabilities:

- **App Groups:** Enable and configure `group.yourname.KhmerInstaller`.
- **Network Extensions:** Enable.

Click **Continue → Register**.


### Step 3: Create the Packet Tunnel App ID

Navigate to **Identifiers → (+) → App IDs → App → Continue**.

- **Description:** `KhmerInstaller Packet Tunnel`
- **Bundle ID Type:** Explicit
- **Bundle ID:** `com.yourname.KhmerInstaller.KunInstallerTunnel`

Enable the following capabilities:

- **App Groups:** Enable and configure `group.yourname.KhmerInstaller`.
- **Network Extensions:** Enable.

Click **Continue → Register**.


---

## Part 2: Create Provisioning Profiles

### Provisioning Profile #1 — Main Application

1. Navigate to **Profiles → (+)**.
2. Under Distribution, select **Ad Hoc**.
3. Click **Continue**.
4. Select the App ID: `com.yourname.KhmerInstaller`.
5. Select your Apple Distribution certificate.
6. Select your iPhone or iPad.
7. Enter the Profile Name: `KhmerInstaller_Main`.
8. Click **Generate → Download**.

Save the downloaded `.mobileprovision` file.

### Provisioning Profile #2 — Packet Tunnel Extension

1. Navigate to **Profiles → (+)**.
2. Under Distribution, select **Ad Hoc**.
3. Click **Continue**.
4. Select the App ID: `com.yourname.KhmerInstaller.KunInstallerTunnel`.
5. Select the same Apple Distribution certificate used for the main application.
6. Select the same iPhone or iPad.
7. Enter the Profile Name: `KhmerInstaller_Tunnel`.
8. Click **Generate → Download**.

Save the downloaded `.mobileprovision` file.

---

## Part 3: Sign KhmerInstaller

You should now have the following:

- Your `.p12` signing certificate and its password
- `KhmerInstaller_Main.mobileprovision`
- `KhmerInstaller_Tunnel.mobileprovision`
- KhmerInstaller unsigned IPA

Download and extract the KhmerInstaller source code from GitHub.

Open Terminal on your Mac, navigate to the extracted KhmerInstaller directory, and run:

`bash Scripts/sign-ipa.sh`

Follow the on-screen instructions to sign your IPA.
