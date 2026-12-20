import CoreImage
import SteamLauncherKit
import SwiftUI

@main struct GloveLinkApp: App {
  init() {
    try? FileManager.default.createDirectory(
      at: LauncherModel.defaultInstallRoot, withIntermediateDirectories: true)
  }
  @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
  @StateObject private var model = LauncherModel()
  @Environment(\.scenePhase) var scene
  var body: some Scene {
    WindowGroup {
      Library(m: model).preferredColorScheme(.dark)
    }.onChange(of: scene, initial: true) { _, s in model.scenePhaseChanged(s) }
  }
}

struct Library: View {
  @ObservedObject var m: LauncherModel
  private enum Panel: Identifiable {
    case about, probe, usb, game, log
    var id: Self { self }
  }
  @State private var panel: Panel?
  @State private var leave = false
  @State private var code = ""
  @State private var login = ""
  @State private var password = ""
  @State private var manual = false
  var body: some View {
    GeometryReader { g in
      let wide = g.size.width > 880
      let margin: CGFloat = wide ? 56 : 26
      ZStack {
        Color(red: 0.09, green: 0.10, blue: 0.13).ignoresSafeArea()
        GeometryReader { screen in
          HeroArt(url: m.profile.screenshotURLs[0])
            .frame(width: screen.size.width, height: screen.size.height)
            .clipped()
        }.ignoresSafeArea()
        LinearGradient(
          colors: [.black.opacity(0.22), .black.opacity(0.04), .black.opacity(0.86)],
          startPoint: .top, endPoint: .bottom
        ).ignoresSafeArea()
        LinearGradient(
          colors: [.black.opacity(0.54), .clear], startPoint: .leading, endPoint: .trailing
        ).ignoresSafeArea()
        VStack(spacing: 12) {
          HStack {
            HStack(spacing: 9) {
              Image(uiImage: GloveboxArt.mark).resizable().frame(width: 36, height: 36).clipShape(
                RoundedRectangle(cornerRadius: 9))
              Text("GloveLink").font(.title3.bold())
            }.padding(6).padding(.trailing, 13).background(.ultraThinMaterial, in: Capsule())
            Spacer()
            Menu {
              Button("Проверка Source 2", systemImage: "cpu") { panel = .probe }
              if m.localReady {
                Button("Запустить Alyx по USB", systemImage: "vision.pro") { panel = .game }
              }
              Button("Журнал запуска Alyx", systemImage: "doc.text") { panel = .log }
              Button("Тест USB с Quest", systemImage: "cable.connector") { panel = .usb }
              Button("О сборке", systemImage: "info.circle") { panel = .about }
              if m.phase == .library || m.phase == .notOwned {
                Button(
                  "Выйти из Steam", systemImage: "rectangle.portrait.and.arrow.right",
                  role: .destructive
                ) { leave = true }.disabled(m.checking)
              }
            } label: {
              Label(m.phase == .library ? m.accountName : "Меню", systemImage: "ellipsis.circle")
                .lineLimit(1).font(.headline).padding(13).background(
                  .ultraThinMaterial, in: Capsule())
            }.tint(.white)
          }
          ScrollView {
            Group {
              if wide {
                HStack(alignment: .bottom, spacing: 26) {
                  heading
                  card.frame(width: 410)
                }
              } else {
                VStack(alignment: .leading, spacing: 24) {
                  heading
                  card
                }
              }
            }.frame(
              maxWidth: .infinity, minHeight: max(0, g.size.height - 156), alignment: .bottomLeading
            )
          }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        }.padding(.horizontal, margin).padding(.vertical, 24)
      }
    }.sheet(item: $panel) { selected in
      NavigationStack {
        Group {
          switch selected {
          case .probe: ProbePanel()
          case .game: USBPanel(game: true)
          case .log: BootLog()
          case .usb: USBPanel()
          case .about:
            List {
              Text("GloveLink · 0.10.1")
              Link("Glovebox", destination: URL(string: "https://github.com/glovebox-vr/glovebox")!)
              Link("Klepton · Max Thomas", destination: URL(string: "https://github.com/shinyquagsire23/Klepton")!)
              NavigationLink("Лицензии") {
                ScrollView {
                  Text(verbatim: Bundle.main.url(forResource: "ThirdPartyNotices", withExtension: "txt")
                    .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "Лицензии недоступны")
                    .font(.footnote).textSelection(.enabled).padding()
                }.navigationTitle("Лицензии")
              }
              if let installed = m.launcher.installed {
                Text("Сборка Alyx " + String(installed.buildID))
              }
              Text(
                "Экспериментальный запуск Source 2 через USB. Для управления установи GloveLink 0.10 на Quest."
              )
              Text(
                "Файлы → На моём iPad → GloveLink → alyx → assets. Перед ручной заменой файлов приостанови загрузку и закрой игру. Устанавливай обновления поверх приложения с тем же идентификатором и командой подписи. Удаление приложения удалит файлы."
              )
              Text("Синхронизация сохранений Steam Cloud отключена.")
            }
          }
        }.toolbar { Button("Закрыть") { panel = nil } }
      }.preferredColorScheme(.dark)
    }.alert("Выйти из Steam?", isPresented: $leave) {
      Button("Выйти", role: .destructive) { m.signOut() }
      Button("Отмена", role: .cancel) {}
    } message: {
      Text("Загрузка остановится. Файлы останутся на iPad.")
    }
    .onChange(of: m.busy) { _, busy in UIApplication.shared.isIdleTimerDisabled = busy }
  }
  var heading: some View {
    VStack(alignment: .leading, spacing: 18) {
      GameTitle(title: "Half-Life: Alyx", size: 60)
      HStack(spacing: 10) {
        Label("Steam", systemImage: m.phase == .library ? "checkmark.circle.fill" : "person.circle")
          .foregroundStyle(Brand.orange)
        Image(systemName: "chevron.right").font(.caption)
        Text("Установка").foregroundStyle(m.phase == .library ? Brand.orange : .white)
        Image(systemName: "chevron.right").font(.caption)
        Text("Проверка")
      }.font(.subheadline.bold())
    }.padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading)
  }
  var card: some View {
    VStack(alignment: .leading, spacing: 16) {
      switch m.phase {
      case .starting, .checkingOwnership:
        ProgressView(m.phase == .starting ? "Подключение к Steam…" : "Проверка лицензии…")
      case .notOwned:
        Text("Игра не найдена в библиотеке").font(.title2.bold())
        Button("Сменить аккаунт") { m.signOut() }
      case .signIn: signIn
      case .library: install
      }
    }.font(.body).buttonStyle(PillButtonStyle()).tint(Brand.orange)
      .frame(maxWidth: .infinity, alignment: .leading).padding(26)
      .background(.black.opacity(0.30), in: RoundedRectangle(cornerRadius: 30))
      .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30))
      .overlay(RoundedRectangle(cornerRadius: 30).stroke(.white.opacity(0.19)))
  }
  @ViewBuilder var signIn: some View {
    Text("Вход в Steam").font(.title.bold())
    if let error = m.signInError { Text(error).foregroundStyle(Brand.link).textSelection(.enabled) }
    switch m.signInStep {
    case .idle:
      if manual {
        TextField("Имя аккаунта", text: $login).textInputAutocapitalization(.never)
          .autocorrectionDisabled().textFieldStyle(.roundedBorder)
        SecureField("Пароль", text: $password).textFieldStyle(.roundedBorder)
        Button("Войти") {
          m.signIn(account: login, password: password)
          password = ""
        }.disabled(login.isEmpty || password.isEmpty)
        Button("Вернуться к QR-коду") { manual = false }.buttonStyle(.plain)
      } else {
        Text("Подтверди владение игрой через Steam Guard. Файлы загрузятся из Steam прямо на iPad.")
          .foregroundStyle(Steam.text)
        Button {
          m.signInQR()
        } label: {
          Label("Войти по QR-коду", systemImage: "qrcode").font(.headline)
        }
        Button("Войти по паролю") { manual = true }.buttonStyle(.plain).foregroundStyle(Brand.link)
      }
    case .working:
      if let url = m.qr, let image = makeCode(url) {
        Image(uiImage: image).interpolation(.none).resizable().scaledToFit().frame(
          width: 206, height: 206
        ).padding(14).background(.white, in: RoundedRectangle(cornerRadius: 16)).frame(
          maxWidth: .infinity)
        Text("Отсканируй код в Steam Guard и подтверди вход GloveLink iPad.").font(.callout)
      } else {
        ProgressView("Подключение…")
      }
    case .approveInApp(let can):
      Text("Подтверди вход в мобильном приложении Steam.")
      if can { Button("Ввести код") { m.useCodeInstead() } }
    case .enterCode(let email):
      Text(email.map { "Код отправлен на \($0)" } ?? "Введи код Steam Guard")
      TextField("Код", text: $code).textInputAutocapitalization(.characters)
        .autocorrectionDisabled().textFieldStyle(.roundedBorder)
      Button("Подтвердить") {
        m.submitCode(code)
        code = ""
      }.disabled(code.isEmpty)
    }
    if m.signInStep != .idle { Button("Отмена") { m.cancelSignIn() }.buttonStyle(.plain) }
  }
  func makeCode(_ s: String) -> UIImage? {
    let f = CIFilter(name: "CIQRCodeGenerator")
    f?.setValue(Data(s.utf8), forKey: "inputMessage")
    guard let im = f?.outputImage, let cg = CIContext().createCGImage(im, from: im.extent) else {
      return nil
    }
    return UIImage(cgImage: cg)
  }
  @ViewBuilder var install: some View {
    switch m.install {
    case .preparing, .unknown: ProgressView("Получение списка файлов…")
    case .notInstalled:
      Text("Установка игры").font(.title.bold())
      Text("Размер · " + m.downloadBytes.bytes)
      if m.savedBytes > 0 {
        Text("Уже на iPad · " + m.savedBytes.bytes).foregroundStyle(Brand.orange)
      }
      if let f = m.freeSpace { Text("Свободно · " + f.bytes).foregroundStyle(Steam.text) }
      if !m.hasRoomForInstall {
        Text("Освободи место для игры и ещё 2 ГБ запаса.").foregroundStyle(Brand.link)
      }
      Button {
        m.startInstall()
      } label: {
        Label(
          m.savedBytes > 0 ? "Продолжить загрузку" : "Скачать на iPad",
          systemImage: "arrow.down.circle")
      }.disabled(!m.hasRoomForInstall)
      Button("Обновить данные") { Task { await m.refreshInstall() } }.buttonStyle(.plain)
        .foregroundStyle(Brand.link)
    case .downloading(let p), .paused(let p):
      HStack {
        Text(m.busy ? "Загрузка" : "Пауза")
        Spacer()
        Text(p.fraction.formatted(.percent.precision(.fractionLength(1)))).foregroundStyle(
          Brand.orange)
      }.font(.title2.bold())
      ProgressView(value: min(1, p.fraction)).tint(Brand.orange)
      Text(p.doneBytes.bytes + " из " + p.totalBytes.bytes).monospacedDigit()
      if m.busy {
        Text(
          String(format: "%.1f МБ/с", p.bytesPerSecond / 1e6)
            + (p.secondsLeft.map { "   ·   ≈ \(max(1,Int(ceil($0/60)))) мин" } ?? "")
        ).foregroundStyle(Steam.text)
        Text(p.currentFile).lineLimit(1).truncationMode(.middle).font(.footnote)
        Button("Приостановить") { m.pauseInstall() }
      } else {
        Button("Продолжить") { m.startInstall() }
      }
    case .failed(let message):
      Text("Загрузка прервана").font(.title2.bold())
      Text(message).textSelection(.enabled)
      Button("Повторить") { Task { await m.refreshInstall() } }
    case .installed(let update):
      Text(update ? "Доступно обновление" : "Игра загружена").font(.title.bold())
      if update {
        Button("Обновить") { m.startInstall() }
      } else {
        Button("Запустить Alyx по USB") { panel = .game }.disabled(m.checking)
        Button("Проверить файлы") { m.verify() }.disabled(m.checking)
        if !m.checkText.isEmpty { Text(m.checkText) }
        Button("Проверить Source 2") { panel = .probe }.buttonStyle(.plain).foregroundStyle(
          Brand.link)
      }
    }
  }
}
