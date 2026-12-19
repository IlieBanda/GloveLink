import Foundation
import SteamLauncherKit
import SwiftUI
import UIKit

/// UI state for the launcher. Every Steam call goes through `SteamLauncher`; this class only
/// turns results into screens.
@MainActor
final class LauncherModel: ObservableObject {
  @Published var savedBytes: UInt64 = 0
  @Published var qr: String?
  @Published var checking = false
  @Published var checkText = ""
  enum Phase: Equatable {
    case starting
    case signIn
    case checkingOwnership
    case notOwned
    case library
  }

  enum SignInStep: Equatable {
    case idle
    case working
    case approveInApp(canEnterCode: Bool)
    case enterCode(email: String?)
  }

  enum InstallState: Equatable {
    case unknown
    case preparing
    case notInstalled
    case downloading(DownloadProgress)
    case paused(DownloadProgress)
    case installed(updateAvailable: Bool)
    case failed(String)
  }

  @Published var phase: Phase = .starting
  @Published var signInStep: SignInStep = .idle
  @Published var signInError: String?
  @Published var accountName = ""
  @Published var install: InstallState = .unknown
  @Published var downloadBytes: UInt64 = 0
  @Published var freeSpace: UInt64?
  @Published var buildID: UInt64 = 0
  /// True between Play and the game starting, while Play waits for the latest saves (`latestSaves`).
  @Published var launching = false
  /// Steam Cloud, as the page shows it: nil until the first sync starts.
  @Published var saves: Saves?
  enum Saves: Equatable {
    case syncing(CloudSync.Progress)
    case synced
    case failed
  }

  struct Preparing: Equatable {
    /// 0...1.
    var fraction: Double
    var secondsLeft: Double?
    /// Says so on the page, so nobody expects the wait every time.
    var firstTimeOnly = true
    var title = "Preparing graphics"
  }

  let profile: GameProfile
  let launcher: SteamLauncher
  private(set) var plan: SteamLauncher.InstallPlan?
  private var passwordSession: SteamAuthSession?
  private var signInTask: Task<Void, Never>?
  private var installTask: Task<Void, Never>?
  private var saveSync: Task<Void, Never>?
  /// The running sync has put every save from the cloud in place; only its uploads are left, so the game may start.
  private var savesInPlace = false
  /// When the running sync last moved on (a stage or a file).
  private var savesMovedAt = Date()
  private var playTask: Task<Void, Never>?
  /// Whether the app is in front. Downloads move to the system's background downloader when it isn't.
  private var isActive = false
  /// A download that should pick up again as soon as the app is back in front.
  private var resumeWhenActive = false
  private var checkingForGloveboxUpdate = false

  /// The system's background downloader for game chunks. One per app; the app delegate needs it
  /// before any window (and model) exists, when the system wakes the app for finished downloads.
  /// Named after the app, so each player's own build (its bundle id carries their team) has its own.
  nonisolated static let backgroundFetcher = BackgroundChunkFetcher(
    identifier: (Bundle.main.bundleIdentifier ?? "io.github.glovebox-vr.launcher") + ".chunks",
    installRoot: defaultInstallRoot)

  init(profile: GameProfile = .halfLifeAlyx, installRoot: URL = LauncherModel.defaultInstallRoot) {
    self.profile = profile
    self.launcher = SteamLauncher(profile: profile, installRoot: installRoot)
    Task { await start() }
  }

  /// The Klepton app reads game data from Documents/alyx/assets.
  nonisolated static var defaultInstallRoot: URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("alyx/assets", isDirectory: true)
  }

  /// What of Documents stays in the device's iCloud backup: the saves (in Steam Cloud too) and the
  /// sync's records of them. The rest, the game (about 60 GB) and its shader cache, downloads or
  /// builds again; a tester's backup was 68.7 GB with it.
  nonisolated static let backupKeeps = [
    "alyx/assets/hlvr/save", "alyx/assets/.launcher-cloud.json", "alyx/assets/.cloud-backups",
  ]

  /// Marks everything else in Documents excluded from backup: on every start (the game and its
  /// shader cache add files beside the saves), after each download, and when a download goes to
  /// the system (the headset backs up overnight, maybe halfway through a first download).
  @discardableResult
  nonisolated static func keepOutOfBackup() -> Task<Void, Never> {
    Task.detached(priority: .utility) {
      _ = BackupExclusion.apply(
        under: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
        keeping: LauncherModel.backupKeeps)
    }
  }

  // MARK: Start

  func start() async {
    Self.keepOutOfBackup()
    if let creds = Keychain.load() {
      accountName = creds.accountName
      await finishSignIn(creds)
    } else {
      phase = .signIn
    }
  }

  // MARK: Sign-in

  func signIn(account: String, password: String) {
    signInError = nil
    signInStep = .working
    signInTask?.cancel()
    qr = nil
    signInTask = Task {
      do {
        let session = try await launcher.beginPasswordSignIn(
          account: account, password: password,
          guardData: Keychain.guardData(for: account))
        passwordSession = session
        accountName = account
        switch session.prompt {
        case .approveInApp(let canEnterCode): signInStep = .approveInApp(canEnterCode: canEnterCode)
        case .deviceCode: signInStep = .enterCode(email: nil)
        case .emailCode(let hint): signInStep = .enterCode(email: hint)
        case .qr: break
        }
        let creds = try await session.waitForApproval()
        await finishSignIn(creds)
      } catch {
        // Cancelled from the Steam Guard screen: back to the form without an error.
        if Task.isCancelled { return }
        signInStep = .idle
        signInError = Self.friendly(error)
      }
    }
  }

  func submitCode(_ code: String) {
    guard let s = passwordSession else { return }
    Task {
      do { try await s.submit(code: code) } catch { signInError = Self.friendly(error) }
    }
  }

  func useCodeInstead() { signInStep = .enterCode(email: nil) }

  func cancelSignIn() {
    signInTask?.cancel()
    qr = nil
    passwordSession = nil
    signInStep = .idle
  }

  private func finishSignIn(_ creds: SteamCredentials) async {
    var creds = creds
    if creds.accountName.isEmpty { creds.accountName = accountName }
    Keychain.save(creds)
    accountName = creds.accountName
    signInStep = .idle
    phase = .checkingOwnership
    do {
      try await launcher.logOn(creds)
      let own = try await launcher.checkOwnership()
      guard own.owned else {
        phase = .notOwned
        return
      }
      phase = .library
      await refreshInstall()
    } catch SteamError.result(let r, _)
      where r == .invalidPassword || r == .accessDenied || r == .expired
    {
      Keychain.clear()
      phase = .signIn
      signInError = "Sign in again"
    } catch {
      phase = .signIn
      signInError = Self.friendly(error)
    }
  }

  func signOut() {
    installTask?.cancel()
    wasDownloading = false
    resumeWhenActive = false
    Task { await Self.backgroundFetcher.stop() }
    Task { await launcher.signOut() }
    Keychain.clear()
    accountName = ""
    install = .unknown
    phase = .signIn
  }

  // MARK: Install

  func refreshInstall() async {
    install = .preparing
    try? FileManager.default.createDirectory(
      at: launcher.installRoot, withIntermediateDirectories: true)
    freeSpace = launcher.freeSpace
    do {
      let p = try await launcher.plan()
      plan = p
      buildID = p.buildID
      downloadBytes = p.totalBytes
      let root = launcher.installRoot
      savedBytes = await Task.detached {
        var bytes: UInt64 = 0
        for d in p.depots {
          let url = root.appendingPathComponent(
            ".steam-journal-\(d.depotID)-\(d.manifest.manifestID)")
          guard let s = try? String(contentsOf: url, encoding: .utf8) else { continue }
          let keys = Set(s.split(separator: "\n").map(String.init))
          for f in d.manifest.files {
            for c in f.chunks where keys.contains("\(f.name)\t\(c.offset)") {
              bytes += UInt64(c.size)
            }
          }
        }
        return bytes
      }.value
      install =
        launcher.installed == nil
        ? .notInstalled : .installed(updateAvailable: launcher.needsUpdate(p))
      // A download that was running when the app last went away picks up on its own.
      if wasDownloading, case .installed(updateAvailable: false) = install {
        wasDownloading = false
      } else if wasDownloading {
        if isActive { startInstall() } else { resumeWhenActive = true }
      }
    } catch {
      install = .failed(Self.friendly(error))
    }
  }

  var hasRoomForInstall: Bool {
    guard let freeSpace else { return true }
    return freeSpace > downloadBytes - min(savedBytes, downloadBytes) + 2_000_000_000
  }

  func startInstall() {
    guard let plan else { return }
    installTask?.cancel()
    resumeWhenActive = false
    wasDownloading = true
    install = .downloading(DownloadProgress(totalBytes: plan.totalBytes))
    installTask = Task {
      do {
        try await runInstall(plan)
        Self.keepOutOfBackup()
        wasDownloading = false
        install = .installed(updateAvailable: false)
      } catch is CancellationError {
      } catch {
        // Cancelled on purpose: paused, signed out, or handed to the background downloader.
        if Task.isCancelled { return }
        if case .paused = install { return }
        install = .failed(Self.friendly(error))
      }
    }
  }

  /// The app fetches from the front of what's left; the system's background downloader takes
  /// a batch from the back, so if the app goes away mid-download the system is already on it.
  /// When the app's share is done it takes back whatever the system hasn't fetched yet.
  private func runInstall(_ plan: SteamLauncher.InstallPlan) async throws {
    let report: @Sendable (DownloadProgress) -> Void = { [weak self] p in
      Task { @MainActor [weak self] in
        guard let self, case .downloading = self.install else { return }
        self.install = .downloading(p)
      }
    }
    let background = Self.backgroundFetcher
    let launcher = self.launcher
    let remaining = await Task.detached { launcher.remainingChunks(plan) }.value
    await background.plan(
      remaining, servers: CDNClient(servers: plan.servers).baseURLs, firstBatchShare: 0.5)
    let pending = await background.pendingNames()
    try await launcher.install(plan, skipping: pending, progress: report)
    if !pending.isEmpty {
      await background.stop()
      try await launcher.install(plan, progress: report)
    }
    await background.stop()
  }

  func pauseInstall() {
    if case .downloading(let p) = install { install = .paused(p) }
    installTask?.cancel()
    wasDownloading = false
    resumeWhenActive = false
    Task { await Self.backgroundFetcher.stop() }
  }

  // MARK: In front, or not

  func scenePhaseChanged(_ phase: ScenePhase) {
    switch phase {
    case .active:
      isActive = true
      if resumeWhenActive { startInstall() }
    case .background:
      isActive = false
      handDownloadToSystem()
    default:
      break
    }
  }

  private func handDownloadToSystem() {
    guard case .downloading = install, let plan else { return }
    resumeWhenActive = true
    let running = installTask
    running?.cancel()
    // A few seconds of grace to finish the hand-off before the app is suspended.
    let assertion = BackgroundAssertion()
    assertion.id = UIApplication.shared.beginBackgroundTask(withName: "Hand download to the system")
    {
      MainActor.assumeIsolated { assertion.end() }
    }
    let launcher = self.launcher
    Task {
      await running?.value  // the journal is flushed when the in-app download stops
      let remaining = await Task.detached { launcher.remainingChunks(plan) }.value
      await Self.backgroundFetcher.plan(
        remaining, servers: CDNClient(servers: plan.servers).baseURLs)
      await Self.keepOutOfBackup().value  // the game so far and the system's chunk folder
      assertion.end()
    }
  }

  /// Set while a download is unfinished, so it resumes by itself after the app is relaunched.
  var localReady: Bool { !checking && !wasDownloading && launcher.installed != nil }
  private var wasDownloading: Bool {
    get { FileManager.default.fileExists(atPath: downloadingMarker.path) }
    set {
      if newValue {
        try? FileManager.default.createDirectory(
          at: launcher.installRoot, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: downloadingMarker.path, contents: Data())
      } else {
        try? FileManager.default.removeItem(at: downloadingMarker)
      }
    }
  }

  private var downloadingMarker: URL {
    launcher.installRoot.appendingPathComponent(".launcher-downloading")
  }

  static func friendly(_ error: Error) -> String {
    if let e = error as? SteamError {
      switch e {
      case .result(let r, _) where r == .invalidPassword: return "Wrong account name or password"
      case .result(let r, _) where r == .rateLimitExceeded:
        return "Too many tries. Wait a few minutes."
      case .result(let r, _) where r == .twoFactorCodeMismatch || r == .invalidLoginAuthCode:
        return "Wrong code"
      case .noServers, .disconnected, .notConnected: return "Can't reach Steam"
      default: return e.description
      }
    }
    return error.localizedDescription
  }
}
/// Extra running time after the app leaves the screen, ended exactly once.
@MainActor private final class BackgroundAssertion {
  var id = UIBackgroundTaskIdentifier.invalid
  func end() {
    guard id != .invalid else { return }
    UIApplication.shared.endBackgroundTask(id)
    id = .invalid
  }
}

extension DownloadProgress {
  init(totalBytes: UInt64) {
    self.init()
    self.totalBytes = totalBytes
  }
}
extension LauncherModel {
  func signInQR() {
    cancelSignIn()
    signInError = nil
    signInStep = .working
    signInTask = Task {
      do {
        let session = try await launcher.beginQRSignIn(deviceName: "GloveLink iPad")
        try Task.checkCancellation()
        qr = session.challengeURL
        let creds = try await session.waitForApproval(onNewChallenge: { url in
          Task { @MainActor in self.qr = url }
        })
        try Task.checkCancellation()
        qr = nil
        await finishSignIn(creds)
      } catch {
        if Task.isCancelled { return }
        qr = nil
        signInStep = .idle
        signInError = Self.friendly(error)
      }
    }
  }
  var busy: Bool {
    if case .downloading = install { return true }
    return false
  }
  func verify() {
    guard let plan, !checking else { return }
    checking = true
    checkText = "Проверка файлов…"
    let l = launcher
    Task {
      let summary = await Task.detached(priority: .utility) {
        var bad = [String]()
        do {
          let cdn = CDNClient(servers: plan.servers)
          for d in plan.depots {
            let dl = DepotDownloader(
              cdn: cdn, depotID: d.depotID, key: d.key, manifest: d.manifest, root: l.installRoot)
            dl.policy = l.profile.policy
            dl.localPath = l.profile.localPath
            bad += try dl.verify()
          }
          return bad.isEmpty
            ? "Проверка пройдена"
            : "Ошибок: \(bad.count) · " + bad.prefix(3).joined(separator: ", ")
        } catch { return error.localizedDescription }
      }.value
      checkText = summary
      checking = false
    }
  }
}
