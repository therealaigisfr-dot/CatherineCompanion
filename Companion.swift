import SwiftUI

@main
struct Companion: App {
    var body: some Scene { WindowGroup { Reader().preferredColorScheme(.dark) } }
}

private let rose = Color(red: 1, green: 0.49, blue: 0.61)
private let ink = Color(red: 0.082, green: 0.06, blue: 0.104)

private extension View {
    @ViewBuilder func floating(radius: CGFloat = 32) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.regularMaterial, in: shape)
        }
    }
}

private enum Panel: String, Identifiable, CaseIterable {
    case scenes = "Выбор сцены", progress = "Прогресс", guide = "Как пользоваться", settings = "Настройки"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .scenes: return "film.stack"
        case .progress: return "chart.bar"
        case .guide: return "book"
        case .settings: return "gearshape"
        }
    }
}

private struct SceneData {
    let name: String
    let lines: [(String, String)]
}

private let scenes = [
    SceneData(name: "Последний поезд", lines: [
        ("Мира", "Ты тоже видишь свет в окне напротив?"),
        ("Лев", "Да. Странно, станцию закрыли ещё в прошлом году."),
        ("Мира", "Тогда кто нам машет с платформы?")]),
    SceneData(name: "Записка", lines: [
        ("Лев", "Смотри, под часами лежит конверт."),
        ("Мира", "Здесь наши имена. И завтрашняя дата.")]),
    SceneData(name: "На мосту", lines: [
        ("Мира", "Слышишь? Поезд всё-таки пришёл."),
        ("Лев", "А часы так и стоят.")])
]

private struct Reader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @AppStorage("demo.scene") private var scene = 0
    @AppStorage("demo.line") private var line = 0
    @AppStorage("demo.answer") private var answer = ""
    @AppStorage("largeText") private var large = false
    @AppStorage("portraits") private var portraits = true
    @State private var menu = false
    @State private var panel: Panel?
    @State private var question = false
    @State private var query = ""

    private var current: SceneData { scenes[scene] }
    private var last: Bool { line == current.lines.count - 1 }
    private var done: Bool { last && scene == scenes.count - 1 }
    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.24) }
    private var hint: String {
        if done { return "Конец демо" }
        if last && scene == 1 { return "Выбрать вопрос" }
        return last ? "Следующая сцена" : "Коснитесь, чтобы продолжить"
    }

    var body: some View {
        ZStack(alignment: .leading) {
            NavigationStack {
                reader
                    .navigationTitle(current.name)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button { toggleMenu() } label: {
                                Image(systemName: "line.3.horizontal").frame(minWidth: 44, minHeight: 44)
                            }.accessibilityLabel("Меню")
                        }
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button { back() } label: {
                                Image(systemName: "arrow.uturn.backward").frame(minWidth: 44, minHeight: 44)
                            }.disabled(line == 0 && scene == 0).accessibilityLabel("Предыдущая реплика")
                        }
                    }
            }
            .accessibilityHidden(menu)
            if menu {
                Color.black.opacity(0.5).ignoresSafeArea().onTapGesture { toggleMenu() }
                    .accessibilityHidden(true)
                sidebar.transition(reduceMotion ? .opacity : .move(edge: .leading))
            }
        }
        .tint(rose)
        .sheet(item: $panel) { item in
            NavigationStack {
                details(item)
                    .navigationTitle(item.rawValue)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { panel = nil }
                    }}
            }.tint(rose)
        }
        .sheet(isPresented: $question) {
            QuestionPicker { value in
                answer = value
                question = false
                jump(2)
            }.tint(rose)
        }
    }

    private var reader: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(max(0, line - 1)...line, id: \.self) { i in
                        card(i).id(scene * 1000 + i)
                    }
                    Spacer(minLength: 36)
                }
                .padding(.horizontal, 18).padding(.top, 20)
                .frame(maxWidth: 660)
                .frame(maxWidth: .infinity, minHeight: bounds.size.height, alignment: .top)
                .contentShape(Rectangle()).onTapGesture { advance() }
            }
            .id(scene * 1000 + line)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: advance) {
                HStack(spacing: 9) {
                    Image(systemName: done ? "checkmark" : "hand.tap")
                    Text(hint).font(.subheadline.weight(.medium))
                }.padding(.horizontal, 18).frame(minHeight: 50).floating()
            }.buttonStyle(.plain).disabled(done).padding(.bottom, 10)
        }
        .background {
            ZStack {
                LinearGradient(colors: [ink, Color(red: 0.25, green: 0.08, blue: 0.16), .black],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [rose.opacity(0.35), .clear], center: .trailing,
                               startRadius: 0, endRadius: 390)
                Image(systemName: "moon.stars.fill").font(.system(size: 144))
                    .foregroundStyle(rose.opacity(0.12)).offset(y: 120).accessibilityHidden(true)
            }.ignoresSafeArea()
        }
    }

    private func card(_ i: Int) -> some View {
        let entry = current.lines[i]
        let active = i == line
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if portraits {
                    Text(String(entry.0.prefix(1))).font(.headline)
                        .frame(width: 38, height: 38)
                        .background(rose.opacity(0.17), in: Circle()).accessibilityHidden(true)
                }
                Text(entry.0).font(.headline)
            }.foregroundStyle(active ? rose : Color.white.opacity(0.78))
            Text(entry.1).font(large ? .title2 : .body).lineSpacing(4)
                .foregroundStyle(Color.white.opacity(active ? 1 : 0.78))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(ink.opacity(opaque ? 1 : (active ? 0.92 : 0.78)), in: shape)
        .overlay(shape.strokeBorder(active ? rose.opacity(0.42) : .white.opacity(0.12)))
        .accessibilityElement(children: .combine)
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Catherine").font(.system(.title, design: .serif).italic().bold())
                    Spacer()
                    Button { toggleMenu() } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel("Закрыть меню")
                }
                Text("ДЕМО").font(.caption.bold()).tracking(2).foregroundStyle(rose)
                Button { toggleMenu() } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Текущая сцена").font(.caption).foregroundStyle(.secondary)
                        Text(current.name).font(.headline)
                        ProgressView(value: Double(line + 1), total: Double(current.lines.count))
                    }.padding(14).background(rose.opacity(0.13), in: RoundedRectangle(cornerRadius: 16))
                }.padding(.vertical, 14)
                ForEach(Panel.allCases) { item in
                    Button {
                        query = ""
                        menu = false
                        panel = item
                    } label: {
                        Label(item.rawValue, systemImage: item.symbol)
                            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                }
            }.padding(20)
        }.frame(maxWidth: 340).buttonStyle(.plain).floating().padding(12)
            .accessibilityAction(.escape) { toggleMenu() }
    }

    @ViewBuilder private func details(_ item: Panel) -> some View {
        switch item {
        case .scenes:
            List {
                ForEach(scenes.indices, id: \.self) { n in
                    if query.isEmpty || scenes[n].name.localizedCaseInsensitiveContains(query) {
                        Button {
                            jump(n)
                            panel = nil
                        } label: {
                            HStack {
                                Text(scenes[n].name)
                                Spacer()
                                if scene == n { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
            }.searchable(text: $query, prompt: "Название сцены")
        case .progress:
            List {
                LabeledContent("Сцена", value: "\(scene + 1) из \(scenes.count)")
                LabeledContent("Реплика", value: "\(line + 1) из \(current.lines.count)")
                if !answer.isEmpty { LabeledContent("Ваш выбор", value: answer) }
            }
        case .guide:
            List {
                Text("Коснитесь области диалога, чтобы перейти к следующей реплике. Стрелка вверху возвращает на шаг назад.")
                Text("Во второй сцене выберите английский вопрос с экрана игры и прочитайте перевод. Повторите свой выбор в игре.")
                Text("Демо содержит три вымышленные сцены. Позиция сохраняется на устройстве.")
            }
        case .settings:
            Form {
                Toggle("Крупный текст", isOn: $large)
                Toggle("Аватары", isOn: $portraits)
                Button("Начать демо заново") { answer = ""; jump(0); panel = nil }
            }
        }
    }

    private func toggleMenu() { withAnimation(motion) { menu.toggle() } }
    private func jump(_ n: Int) {
        line = 0
        scene = n
    }
    private func advance() {
        if done { return }
        if !last { line += 1 }
        else if scene == 1 { question = true }
        else { jump(scene + 1) }
    }
    private func back() {
        if line > 0 { line -= 1 }
        else if scene > 0 {
            scene -= 1
            line = current.lines.count - 1
        }
    }
}

private struct QuestionPicker: View {
    let select: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private let prompts = ["Where should we meet?", "When should we leave?"]
    private let russian = ["Где встретимся?", "Когда отправимся?"]
    private let options = [["У моста", "На станции"], ["Сейчас", "Утром"]]
    var body: some View {
        NavigationStack {
            List {
                ForEach(prompts.indices, id: \.self) { n in
                    if query.isEmpty || prompts[n].localizedCaseInsensitiveContains(query) {
                        NavigationLink(prompts[n]) {
                            List {
                                Section {
                                    ForEach(options[n], id: \.self) { choice in
                                        Button(choice) { select(choice) }
                                    }
                                } header: { Text(russian[n]).font(.title2).textCase(nil) }
                            }.navigationTitle("Ваш ответ")
                        }
                    }
                }
            }.navigationTitle("Вопрос на экране")
                .searchable(text: $query, prompt: "Поиск на английском")
                .toolbar { ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }}
        }
    }
}

