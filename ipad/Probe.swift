import SwiftUI

struct ProbePanel: View {
  @State private var log = UserDefaults.standard.string(forKey: "trace") ?? ""
  @State private var started = false
  @State private var done = false
  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      Text("GLOVELINK    /    ALYX    •    01").font(.headline.monospaced()).foregroundStyle(
        .orange)
      Text("Source 2 · Загрузка модулей").font(.largeTitle.bold())
      Text("Тест ARM64 на iPad · Без запуска карты и VR. Журнал сохраняется между запусками.")
        .foregroundStyle(.secondary)
      HStack {
        Button(started ? (done ? "Тест завершён" : "Загрузка…") : "Проверить движок") {
          started = true
          log = "Alyx · iPadOS \(UIDevice.current.systemVersion) · \(Date())\n"
          DispatchQueue.global(qos: .userInitiated).async {
            testAlyx { line in
              DispatchQueue.main.sync {
                log += line + "\n"
                UserDefaults.standard.set(log, forKey: "trace")
                if line.hasPrefix("→") || line.contains("Вызов") {
                  UserDefaults.standard.synchronize()
                }
              }
            }
            DispatchQueue.main.async { done = true }
          }
        }.disabled(started).buttonStyle(.borderedProminent).tint(.orange)
        Spacer()
        if !log.isEmpty {
          ShareLink(item: log) { Label("Отправить журнал", systemImage: "square.and.arrow.up") }
        }
      }
      ScrollViewReader { proxy in
        ScrollView {
          Text(log).font(.system(.body, design: .monospaced)).frame(
            maxWidth: .infinity, alignment: .leading
          ).textSelection(.enabled)
          Color.clear.frame(height: 1).id("end")
        }.onChange(of: log) { _, _ in proxy.scrollTo("end") }
      }
    }.padding(32).background(Color(white: 0.075).ignoresSafeArea())
  }
}
