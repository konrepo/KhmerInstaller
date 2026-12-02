import Foundation
import UIKit
import Combine

@MainActor
final class IOSInstallationCoordinator: ObservableObject {

    enum InstallationError: LocalizedError {
        case invalidIPA
        case invalidMetadata
        case serverUnavailable
        case manifestUnavailable
        case handoffFailed

        var errorDescription: String? {
            switch self {
            case .invalidIPA:
                return "The signed IPA is unavailable."
            case .invalidMetadata:
                return "Application installation metadata is incomplete."
            case .serverUnavailable:
                return "Unable to start the local installation server."
            case .manifestUnavailable:
                return "Unable to prepare the installation manifest."
            case .handoffFailed:
                return "Unable to open Apple's installation service."
            }
        }
    }

    @Published private(set) var isPreparing = false
    @Published private(set) var isRunning = false
    @Published private(set) var downloadProgress: Double = 0
    @Published private(set) var downloadCompleted = false
    @Published private(set) var installationCompleted = false
    @Published private(set) var handoffOpened = false
    @Published private(set) var status = "Ready to install."
    @Published private(set) var errorMessage: String?

    private let server = IOSLocalInstallServer()

    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    func install(
        ipa: URL,
        bundleID: String,
        name: String,
        version: String
    ) async {

        guard !isPreparing, !isRunning else {
            return
        }

        guard !bundleID.isEmpty,
              !name.isEmpty,
              !version.isEmpty,
              FileManager.default.fileExists(atPath: ipa.path) else {
            errorMessage = InstallationError.invalidMetadata.localizedDescription
            return
        }

        isPreparing = true
        downloadProgress = 0
        downloadCompleted = false
        installationCompleted = false
        handoffOpened = false
        errorMessage = nil
        status = "Preparing local installation..."

        do {
            beginBackgroundExecution()

            server.onProgress = { [weak self] fraction in
                Task { @MainActor in
                    guard let self else { return }

                    self.downloadProgress = fraction

                    if fraction >= 0.999 {
                        self.downloadProgress = 1
                        self.downloadCompleted = true
                        self.status = self.handoffOpened
                            ? "Download and installation handoff completed."
                            : "Download completed. Waiting for iOS installation handoff."
                    } else {
                        self.status = "Downloading application..."
                    }
                }
            }

            _ = try server.start(ipa: ipa)

            guard let payloadURL = URL(string: server.payloadURL),
                  payloadURL.host == "127.0.0.1",
                  payloadURL.scheme == "http" else {
                throw InstallationError.serverUnavailable
            }

            isRunning = true
            status = "Generating installation manifest..."

            let manifest = try await IOSInstallationManifest.generate(
                bundleID: bundleID,
                name: name,
                version: version,
                fetchURL: payloadURL
            )

            status = "Opening Apple's installation service..."

            let opened = await UIApplication.shared.open(
                manifest.installationURL
            )

            guard opened else {
                throw InstallationError.handoffFailed
            }

            handoffOpened = true
            status = downloadCompleted
                ? "Download and installation handoff completed."
                : "Installation handoff opened. Waiting for download..."

            isPreparing = false

        } catch {
            errorMessage = error.localizedDescription
            status = "Installation preparation failed."
            stop()
        }
    }

    func confirmInstallationCompleted() {
        guard downloadCompleted, isRunning else {
            return
        }

        installationCompleted = true
        status = "Installation completed."

        server.stop()
        isRunning = false
        isPreparing = false

        endBackgroundExecution()
    }

    func stop() {
        server.stop()

        isRunning = false
        isPreparing = false

        if !downloadCompleted {
            downloadProgress = 0
        }

        endBackgroundExecution()

        if errorMessage == nil {
            status = downloadCompleted
                ? "Download completed. Installation was not confirmed."
                : "Installation session stopped."
        }
    }

    private func beginBackgroundExecution() {
        guard backgroundTask == .invalid else {
            return
        }

        backgroundTask = UIApplication.shared.beginBackgroundTask(
            withName: "KhmerInstallerInstallation"
        ) { [weak self] in
            Task { @MainActor in
                guard let self else { return }

                self.errorMessage =
                    "Background execution expired. The installation server was stopped."

                self.status = "Installation session interrupted."
                self.stop()
            }
        }
    }

    private func endBackgroundExecution() {
        guard backgroundTask != .invalid else {
            return
        }

        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
