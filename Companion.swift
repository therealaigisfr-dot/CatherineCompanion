import SwiftUI
import UIKit

private let portraitsByName = [
    "Винсент": "vincent", "Винсент (кошмар)": "vincent_nightmare",
    "Кэтрин": "catherine", "Кэтрин Макбрайд": "katherine",
    "Рин": "rin", "Орландо": "orlando", "Джонни": "jonny", "Тоби": "toby",
    "Эрика": "erica", "Босс": "boss", "Мэттон": "mutton", "Триша": "trisha",
    "Стив": "steve", "Архангел": "archangel", "Родерик": "roderick", "Астарот": "astaroth"
]
private func art(_ path: String) -> Image {
    let full = "Assets/" + path + ".png"
    if let image = UIImage(named: full) { return Image(uiImage: image) }
    return Image(uiImage: UIImage(named: "Assets/Icons/generic.png") ?? UIImage())
}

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
        ("Рин", "Ты тоже видишь свет в окне напротив?"),
        ("Винсент", "Да. Странно, станцию закрыли ещё в прошлом году."),
        ("Рин", "Тогда кто нам машет с платформы?")]),
    SceneData(name: "Записка", lines: [
        ("Винсент", "Смотри, под часами лежит конверт."),
        ("Рин", "Здесь наши имена. И завтрашняя дата.")]),
    SceneData(name: "На мосту", lines: [
        ("Рин", "Слышишь? Поезд всё-таки пришёл."),
        ("Винсент", "А часы так и стоят.")])
]

private struct Bubble: Identifiable {
    let scene: Int
    let line: Int
    var id: String { "\(scene)-\(line)" }
}

private let transcript = scenes.indices.flatMap { chapter in
    scenes[chapter].lines.indices.map { Bubble(scene: chapter, line: $0) }
}

private struct BottomEdge: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct Reader: View {
    @AppStorage("demo.firstSeen") private var firstSeen = 0
    @State private var readingHistory = false
    private var cursor: Int { scenes.prefix(scene).reduce(line) { $0 + $1.lines.count } }
    private var start: Int { min(max(0, firstSeen), cursor) }
    private var arrival: AnyTransition {
        reduceMotion ? .identity : .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 16)), removal: .opacity)
    }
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
                            }.disabled(cursor == start).accessibilityLabel("Предыдущая реплика")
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
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                GeometryReader { bounds in
                    ScrollView {
                        VStack(spacing: 14) {
                            ForEach(transcript[start...cursor]) { bubble in
                                VStack(spacing: 12) {
                                    if bubble.line == 0 {
                                        Text(scenes[bubble.scene].name)
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 14).padding(.vertical, 6)
                                            .background(.black.opacity(0.62), in: Capsule())
                                    }
                                    card(bubble)
                                }
                                .id(bubble.id).transition(arrival)
                            }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .frame(maxWidth: 660)
                        .frame(maxWidth: .infinity, minHeight: bounds.size.height, alignment: .top)
                        .background(GeometryReader { box in
                            Color.clear.preference(key: BottomEdge.self,
                                value: box.frame(in: .named("reader")).maxY)
                        })
                        .contentShape(Rectangle()).onTapGesture { proceed(proxy) }
                        .animation(motion, value: cursor)
                    }
                    .coordinateSpace(name: "reader")
                    .onPreferenceChange(BottomEdge.self) { edge in
                        readingHistory = edge > bounds.size.height + 40
                    }
                    .onAppear { reveal(proxy, animated: false) }
                    .onChange(of: cursor) { _ in reveal(proxy, animated: true) }
                }
                Button { proceed(proxy) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: readingHistory ? "arrow.down" : (done ? "checkmark" : "hand.tap"))
                        Text(readingHistory ? "К последней реплике" : hint)
                            .font(.subheadline.weight(.medium))
                    }.padding(.horizontal, 18).frame(minHeight: 50).floating()
                }.buttonStyle(.plain).disabled(done && !readingHistory).padding(.bottom, 10)
            }
        }
        .background {
            ZStack {
                GeometryReader { box in
                    art("Background/background").resizable().scaledToFill()
                        .frame(width: box.size.width, height: box.size.height).clipped()
                        .accessibilityHidden(true)
                }
                LinearGradient(colors: [.black.opacity(0.64), .black.opacity(0.16), .black.opacity(0.62)],
                               startPoint: .top, endPoint: .bottom)
            }.ignoresSafeArea()
        }
    }

    private func reveal(_ proxy: ScrollViewProxy, animated: Bool) {
        let id = transcript[cursor].id
        DispatchQueue.main.async {
            withAnimation(animated ? motion : nil) { proxy.scrollTo(id, anchor: .bottom) }
        }
    }

    private func proceed(_ proxy: ScrollViewProxy) {
        if readingHistory { reveal(proxy, animated: true) }
        else { advance() }
    }

    private func card(_ bubble: Bubble) -> some View {
        let entry = scenes[bubble.scene].lines[bubble.line]
        let active = bubble.scene == scene && bubble.line == line
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if portraits {
                    art("Icons/" + (portraitsByName[entry.0] ?? "generic"))
                        .resizable().scaledToFill()
                        .frame(width: 48, height: 48).clipShape(Circle())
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
                    art("Logo/logo").resizable().scaledToFit().frame(maxWidth: 182).accessibilityLabel("Catherine")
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
                            firstSeen = scenes.prefix(n).reduce(0) { $0 + $1.lines.count }; answer = ""; jump(n)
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
                Text("Коснитесь области диалога, чтобы перейти к следующей реплике. Прокрутите вверх, чтобы перечитать диалог. Кнопка внизу вернёт вас к последней реплике. Стрелка вверху отменяет последний шаг.")
                Text("Во второй сцене выберите английский вопрос с экрана игры и прочитайте перевод. Повторите свой выбор в игре.")
                Text("Демо содержит три вымышленные сцены. Позиция сохраняется на устройстве.")
            }
        case .settings:
            Form {
                Toggle("Крупный текст", isOn: $large)
                Toggle("Аватары", isOn: $portraits)
                Button("Начать демо заново") { firstSeen = 0; answer = ""; jump(0); panel = nil }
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
        guard cursor > start else { return }
        if scene == 2 && line == 0 { answer = "" }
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


