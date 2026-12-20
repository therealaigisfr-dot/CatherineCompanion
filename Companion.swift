import SwiftUI
import UIKit
import UniformTypeIdentifiers

private let releaseName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "—"
private let buildNumber = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "—"

private struct StoryData {
    let route: [EventPage]
    let archive: [EventPage]
    let films: FilmTracks
    let source: String
    init?(_ files: [String:Data], _ source: String) {
        let decoder = JSONDecoder()
        guard let a = files["Story/route.json"], let b = files["Story/films.json"],
              let c = files["Story/events.json"],
              let route = try? decoder.decode([EventPage].self, from: a),
              let films = try? decoder.decode(FilmTracks.self, from: b),
              let pages = try? decoder.decode([EventPage].self, from: c),
              !route.isEmpty, !pages.isEmpty, let ru = films["ru"], !ru.isEmpty else { return nil }
        let ids = Set(route.map(\.id))
        guard ids.count == route.count, route.contains(where: { $0.start == true }) else { return nil }
        for p in route {
            if !p.lines.contains(where: { !$0.ru.isEmpty }) { return nil }
            if let choices = p.choices, choices.count != 2 || p.left == nil { return nil }
            if p.next != nil && p.left != nil { return nil }
            if let film = p.film, ru[film]?.isEmpty != false { return nil }
            if (p.left == nil) != (p.right == nil) { return nil }
            for link in [p.next,p.left,p.right].compactMap({ $0 }) {
                if !ids.contains(link) { return nil }
            }
        }
        for group in films.values {
            for track in group.values {
                var last = 0.0
                guard !track.isEmpty else { return nil }
                for cue in track {
                    guard cue.start >= last, cue.end > cue.start, cue.end <= 360000,
                          !cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                    last = cue.start
                }
            }
        }
        var ordered: [EventPage] = []
        if let file = files["Story/timeline.json"] {
            ordered = (try? decoder.decode([EventPage].self, from: file)) ?? []
        }
        self.archive = (ordered + pages).filter { !$0.lines.isEmpty }
        self.route = route
        self.films = films
        self.source = source
    }
}

private let portraitsByName = [
    "Винсент": "vincent", "Винсент (кошмар)": "vincent_nightmare",
    "Кэтрин": "catherine", "Кэтрин Макбрайд": "katherine",
    "Рин": "rin", "Орландо": "orlando", "Джонни": "jonny", "Тоби": "toby",
    "Эрика": "erica", "Босс": "boss", "Мэттон": "mutton", "Триша": "trisha",
    "Стив": "steve", "Архангел": "archangel", "Родерик": "roderick", "Астарот": "astaroth"
]
private enum Artwork {
    static let imported = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Reader.plist")
    static var pack: [String: Data] = {
        if let data = try? Data(contentsOf: imported), let decoded = try? decode(data) { return decoded }
        return [:]
    }()
    static var story: StoryData? = resolve()
    static func resolve() -> StoryData? {
        let root = Bundle.main.bundleURL
        if let data = try? Data(contentsOf: root.appendingPathComponent("Story.plist")),
           let files = try? PropertyListDecoder().decode([String:Data].self, from: data),
           let current = StoryData(files,"Встроенный") { return current }
        var files: [String:Data] = [:]
        for key in ["route","films","events","timeline"] {
            let path = "Story/" + key + ".json"
            files[path] = try? Data(contentsOf: root.appendingPathComponent("Assets/" + path))
        }
        return StoryData(files,"Встроенный") ?? StoryData(pack,"Из файла")
    }
    static func decode(_ data: Data) throws -> [String: Data] {
        let dict = try PropertyListDecoder().decode([String: Data].self, from: data)
        guard let raw = dict["Confession/questions.json"],
              let rows = try? JSONDecoder().decode([BoothQuestion].self, from: raw),
              rows.count == 96, rows.allSatisfy({ $0.en.count == 3 && $0.ru.count == 3 })
        else { throw CocoaError(.fileReadCorruptFile) }
        let required = ["Logo/logo.png","Background/background.png","Confession/bg.webp","Confession/left.webp","Confession/right.webp","Icons/generic.png"]
        for name in required {
            guard let bytes = dict[name], UIImage(data: bytes) != nil else { throw CocoaError(.fileReadCorruptFile) }
        }
        return dict
    }
    static func install(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) < 25000000 else { throw CocoaError(.fileReadTooLarge) }
        let data = try Data(contentsOf: url)
        let decoded = try decode(data)
        guard StoryData(decoded,"Из файла") != nil else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: imported.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: imported, options: .atomic)
        pack = decoded
        story = resolve()
        images.removeAllObjects()
        BoothQuestion.all = BoothQuestion.load()
    }
    static func bytes(_ name: String) -> Data? {
        if let data = pack[name] { return data }
        return try? Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Assets/" + name))
    }
    static let images = NSCache<NSString, UIImage>()
    static func read(_ name: String) -> UIImage? {
        if let image = images.object(forKey: name as NSString) { return image }
        guard let data = bytes(name), let image = UIImage(data: data) else { return nil }
        images.setObject(image, forKey: name as NSString)
        return image
    }
}
private func art(_ path: String) -> Image {
    if let image = Artwork.read(path + ".png") { return Image(uiImage: image) }
    if path.hasPrefix("Icons/"), let generic = Artwork.read("Icons/generic.png") { return Image(uiImage: generic) }
    return path.hasPrefix("Icons/") ? Image(systemName: "person.circle.fill") : Image(uiImage: UIImage())
}

private struct StoryStatus: View {
    var body: some View {
        if let story = Artwork.story {
            LabeledContent("Сюжет", value: story.source)
            LabeledContent("Сцены и развилки", value: String(story.route.count))
            LabeledContent("Аниме · RU", value: String(story.films["ru"]?.count ?? 0))
        } else {
            Text("Сюжет не загружен. Выберите полный пакет ресурсов.").foregroundStyle(.orange)
        }
    }
}

private struct AssetImport: View {
    @State private var choosing = false
    @State private var error = false
    @Binding var revision: Int
    var body: some View {
        Button("Загрузить ресурсы из файла") { choosing = true }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.data]) { result in
                do {
                    try Artwork.install(result.get())
                    revision += 1
                } catch { self.error = true }
            }
            .alert("Не удалось загрузить ресурсы", isPresented: $error) {
                Button("ОК", role: .cancel) {}
            } message: { Text("Нужен полный пакет .plist со сценами, переходами и роликами. Старые ресурсы не изменены.") }
    }
}

private struct ArrivalMotion: ViewModifier {
    let mine: Bool
    let enabled: Bool
    let reduce: Bool
    @State private var shown = false
    func body(content: Content) -> some View {
        let entering = enabled && !shown
        return content
            .opacity(entering ? 0 : 1)
            .scaleEffect(entering && !reduce ? 0.86 : 1, anchor: mine ? .bottomTrailing : .bottomLeading)
            .offset(x: entering && !reduce ? (mine ? 20 : -20) : 0, y: entering && !reduce ? 56 : 0)
            .task {
                guard enabled else { shown = true; return }
                do { try await Task.sleep(nanoseconds: 32_000_000) } catch { return }
                withAnimation(reduce ? .easeOut(duration: 0.36) : .spring(response: 0.52, dampingFraction: 0.64)) {
                    shown = true
                }
            }
    }
}

private extension View {
    @ViewBuilder func readerControls() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large).tint(.white)
        } else {
            self.buttonStyle(.bordered).controlSize(.large).tint(.white)
        }
    }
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
    case scenes = "Главы демо", branches = "Ветки демо", progress = "Прогресс демо", guide = "Как пользоваться", settings = "Настройки"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .branches: return "arrow.triangle.branch"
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

private let questions = ["Where should we meet?", "When should we leave?"]
private let prompts = ["Где встретимся?", "Когда отправимся?"]
private let options = [["У моста", "На станции"], ["Сейчас", "Утром"]]
private func story(_ place: Int, _ time: Int) -> [SceneData] {
    [
    SceneData(name: "Последний поезд", lines: [
        ("Рин", "Ты тоже видишь свет в окне напротив?"),
        ("Винсент", "Да. Странно, станцию закрыли ещё в прошлом году."),
        ("Рин", "Я пойду за фонариком. Давай договоримся о встрече.")]),
    SceneData(name: "Записка", lines: [
        ("Винсент", place == 1 ? "Смотри, в кассе оставили конверт." : "Смотри, под перилами моста спрятан конверт."),
        ("Рин", "Здесь наши имена. И завтрашняя дата. Нужно решить, когда идти.")]),
    SceneData(name: place == 1 ? "На станции" : "На мосту", lines: [
        ("Рин", time == 1 ? "Уже рассвело. Слышишь? Поезд всё-таки пришёл." : "Мы как раз успели. Слышишь гудок?"),
        ("Винсент (кошмар)", place == 1 ? "На табло наши имена. А часы так и стоят." : "С моста видно, что в поезде никого нет.")])
]
}

private struct Bubble: Identifiable {
    let scene: Int
    let line: Int
    var id: String { "\(scene)-\(line)" }
}

private let template = story(-1, -1)
private let transcript = template.indices.flatMap { chapter in
    template[chapter].lines.indices.map { Bubble(scene: chapter, line: $0) }
}

private struct FooterHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct BottomEdge: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct Reader: View {
    @AppStorage("demo.firstSeen") private var firstSeen = 0
    @GestureState private var dragging = false
    @State private var pull: CGFloat = 0
    @State private var eligible: Bool?
    private var pullFraction: CGFloat { min(1, pull / 84) }
    private var spring: Animation? {
        reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.62, blendDuration: 0.08)
    }

    private var pullGesture: some Gesture {
        DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { value in
                let y = -value.translation.height
                if eligible == nil {
                    eligible = swipe && !readingHistory && !last && !menu && panel == nil
                        && y > abs(value.translation.width) * 1.15
                }
                guard eligible == true else { return }
                pull = min(160, max(0, y))
            }
            .onEnded { value in
                let y = -value.translation.height
                let commit = eligible == true && !last && !menu && panel == nil
                    && y >= 56 && y > abs(value.translation.width)
                eligible = nil
                withAnimation(spring) {
                    pull = 0
                    if commit { line += 1 }
                }
            }
    }

    @State private var footerHeight: CGFloat = 64
    @State private var readingHistory = false
    private var cursor: Int { scenes.prefix(scene).reduce(line) { $0 + $1.lines.count } }
    private var start: Int { min(max(0, firstSeen), cursor) }
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @AppStorage("reader.fullMotion") private var fullMotion = false
    @State private var revision = 0
    private var reduceMotion: Bool { systemReduce && !fullMotion }
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @AppStorage("demo.scene") private var scene = 0
    @AppStorage("demo.line") private var line = 0
    @AppStorage("branch.place") private var place = -1
    @AppStorage("branch.time") private var time = -1
    private var answers: [Int] { [place, time] }
    private var scenes: [SceneData] { story(place, time) }
    @AppStorage("largeText") private var large = false
    @AppStorage("portraits") private var portraits = true
    @State private var menu = false
    @State private var archiveOpen = Artwork.story != nil
    @State private var cinemaOpen = false
    @State private var boothOpen = false
    @State private var panel: Panel?
    @AppStorage("reader.swipe") private var swipe = false
    @State private var query = ""

    private var current: SceneData { scenes[scene] }
    private var last: Bool { line == current.lines.count - 1 }
    private var done: Bool { last && scene == scenes.count - 1 }
    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.24) }
    private var hint: String {
        done ? "Ветки · Конец демо" : "Коснитесь, чтобы продолжить"
    }

    var body: some View {
        ZStack(alignment: .leading) {
            reader
            .allowsHitTesting(!menu)
            .onChange(of: dragging) { active in
                if !active {
                    DispatchQueue.main.async {
                        if !dragging { eligible = nil; withAnimation(spring) { pull = 0 } }
                    }
                }
            }
            .accessibilityHidden(menu)
            Color.black.opacity(menu ? 0.5 : 0).ignoresSafeArea()
                .animation(.easeInOut(duration: 0.3), value: menu)
                .onTapGesture { toggleMenu() }.allowsHitTesting(menu).accessibilityHidden(true).zIndex(2)
            sidebar
                .offset(x: menu || reduceMotion ? 0 : -390)
                .opacity(menu ? 1 : 0)
                .animation(reduceMotion ? .easeInOut(duration: 0.35) : .spring(response: 0.48, dampingFraction: 0.82), value: menu)
                .allowsHitTesting(menu).accessibilityHidden(!menu).zIndex(3)
        }
        .id(revision)
        .tint(rose)
        .fullScreenCover(isPresented: $boothOpen) { Confessional(isOpen: $boothOpen) }
        .fullScreenCover(isPresented: $archiveOpen) { EventLibrary(open: $archiveOpen) }
        .fullScreenCover(isPresented: $cinemaOpen) { Cinema(isOpen: $cinemaOpen) }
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
        .onAppear {
            if scene > 0 && place < 0 { time = -1; review(0) }
        }
    }

    private func review(_ n: Int) {
        panel = nil
        firstSeen = min(firstSeen, scenes.prefix(n).reduce(0) { $0 + $1.lines.count })
        jump(n)
        line = scenes[n].lines.count - 1
    }

    private func decision(_ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(questions[n]).font(.footnote).foregroundStyle(.secondary)
            Text(prompts[n]).font(.title3.bold())
            if scene == n {
                ForEach(0..<2, id: \.self) { choice in
                    let selected = answers[n] == choice
                    Button {
                        guard answers[n] != choice else { return }
                        if n == 0 { place = choice; time = -1 } else { time = choice }
                    } label: {
                        HStack {
                            Text(options[n][choice])
                            if selected { Image(systemName: "checkmark") }
                        }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(selected ? ink : .white)
                        .background(selected ? rose : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain)
                }
                if n == 0 && time >= 0 {
                    Text("Другой ответ отменит последующий выбор.").font(.footnote)
                }
            } else if answers[n] >= 0 {
                Button("✓ " + options[n][answers[n]] + " · Изменить") { review(n) }
                    .frame(minHeight: 44)
            }
        }
    }

    private func fork(_ chosen: Int) -> some View {
        GeometryReader { box in
            ForEach(0..<2, id: \.self) { n in
                Path { path in
                    let x = box.size.width * (n == 0 ? 0.25 : 0.75)
                    let mid = box.size.width / 2
                    path.move(to: CGPoint(x: mid, y: 0))
                    path.addCurve(to: CGPoint(x: x, y: 38),
                        control1: CGPoint(x: mid, y: 28), control2: CGPoint(x: x, y: 10))
                }.stroke(chosen == n ? rose : Color.white.opacity(0.26), lineWidth: 2)
            }
        }.frame(height: 38)
    }

    private func node(_ title: String, active: Bool, target: Int) -> some View {
        Button { review(target) } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(6).frame(maxWidth: .infinity, minHeight: 62)
                .foregroundStyle(active ? rose : Color.white)
                .background(active ? rose.opacity(0.17) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(active ? rose : Color.white.opacity(0.25)))
        }.buttonStyle(.plain).padding(.horizontal, 3)
         .disabled(answers[target] < 0 && (scene < target || (scene == target && !last)))
    }

    private var tree: some View {
        ScrollView {
            Text("Ваш путь отмечен розовым. Нажмите на ветку, чтобы вернуться к вопросу.")
                .font(.subheadline).foregroundStyle(.secondary).padding()
            VStack(spacing: 0) {
                node(prompts[0], active: true, target: 0).frame(maxWidth: 245)
                fork(place)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<2, id: \.self) { v in
                        let currentPath = place == v
                        VStack(spacing: 0) {
                            node(options[0][v], active: currentPath, target: 0)
                            Rectangle().fill(currentPath ? rose : Color.white.opacity(0.25)).frame(width: 2, height: 20)
                            node(prompts[1], active: currentPath, target: currentPath ? 1 : 0)
                            fork(currentPath ? time : -1)
                            HStack(alignment: .top, spacing: 0) {
                                ForEach(0..<2, id: \.self) { t in
                                    let selected = currentPath && time == t
                                    let label = options[1][t] + "\n" + (v == 0 ? "Мост" : "Станция")
                                    node((selected ? "✓ " : "") + label, active: selected, target: currentPath ? 1 : 0)
                                }
                            }
                        }.frame(maxWidth: .infinity)
                    }
                }
            }.padding(.horizontal, 6).padding(.bottom)
        }
    }

    private func surfaceTap(_ proxy: ScrollViewProxy) {
        guard !swipe, !menu, panel == nil else { return }
        if !last { advance() }
        else if readingHistory { reveal(proxy, animated: true) }
    }

    private func header(_ proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 0) {
            Button { toggleMenu() } label: {
                Image(systemName: "line.3.horizontal").font(.title3.bold()).frame(width: 26, height: 26).contentShape(Rectangle())
            }.accessibilityLabel("Меню")
            VStack(spacing: 2) {
                Text("ГЛАВА 0\(scene + 1) / 03").font(.caption2.bold()).tracking(1.3).foregroundStyle(rose)
                Text(current.name).font(.headline).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity, minHeight: 50)
             .contentShape(Rectangle()).onTapGesture { surfaceTap(proxy) }
            Button { back() } label: {
                Image(systemName: "arrow.uturn.backward").font(.title3.bold()).frame(width: 26, height: 26).contentShape(Rectangle())
            }.opacity(cursor == start ? 0.32 : 1).disabled(cursor == start).accessibilityLabel("Предыдущая реплика")
        }.readerControls().padding(.horizontal, 16).padding(.vertical, 4).zIndex(1)
    }

    @ViewBuilder private func footer(_ proxy: ScrollViewProxy) -> some View {
                if last && !done && answers[scene] < 0 {
                    Text("Выберите ответ под вопросом").font(.subheadline)
                        .padding(14).floating().padding(.bottom, 10)
                } else if last && !done {
                    Button { advance() } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Следующая глава · 0\(scene + 2)")
                                    .font(.subheadline.bold()).textCase(.uppercase)
                                Text(scenes[scene + 1].name)
                                    .font(.title2.bold())
                            }
                            Spacer()
                            Image(systemName: "arrow.right").font(.title2.bold())
                        }.multilineTextAlignment(.leading).foregroundStyle(ink)
                         .padding(.horizontal, 22).padding(.vertical, 14)
                         .frame(maxWidth: 620, minHeight: 80)
                         .background(rose.gradient, in: RoundedRectangle(cornerRadius: 25))
                    }.buttonStyle(.plain).padding(.horizontal, 16).padding(.bottom, 10)
                } else if swipe && !last {
                    VStack(spacing: 5) {
                        Image(systemName: "chevron.up.2")
                            .font(.headline.bold()).foregroundStyle(rose)
                            .offset(y: reduceMotion ? 0 : -6 * pullFraction)
                        Text(pull >= 56 ? "Отпустите, чтобы продолжить" : "Потяните вверх, чтобы продолжить")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(pull >= 56 ? rose : Color.white)
                            .multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity, minHeight: 64)
                    .contentShape(Rectangle()).padding(.bottom, 8)
                    .accessibilityElement(children: .ignore)
                    .simultaneousGesture(pullGesture)
                    .accessibilityLabel("Следующая реплика")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { if !last { advance() } }
                } else if !last {
                    Text("Коснитесь экрана, чтобы продолжить")
                        .font(.subheadline.weight(.medium)).shadow(radius: 4)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .contentShape(Rectangle())
                        .onTapGesture { surfaceTap(proxy) }
                        .accessibilityAction { surfaceTap(proxy) }
                } else {
                    Button { proceed(proxy) } label: {
                        Label(hint, systemImage: "arrow.triangle.branch")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 18).frame(minHeight: 50).floating()
                    }.buttonStyle(.plain).padding(.bottom, 10)
                }
    }

    private var reader: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                GeometryReader { bounds in
                    let bottom = footerHeight + bounds.safeAreaInsets.bottom
                    ScrollView {
                        VStack(spacing: 0) {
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
                                .id(bubble.id).transition(.identity)
                            }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .frame(maxWidth: 660)
                        .frame(maxWidth: .infinity, minHeight: max(0, bounds.size.height - footerHeight), alignment: .top)
                        Color.clear.frame(height: bottom).id("reader-end")
                        }
                        .background(GeometryReader { box in
                            Color.clear.preference(key: BottomEdge.self,
                                value: box.frame(in: .named("reader")).maxY)
                        })
                        .contentShape(Rectangle())
                        .onTapGesture { surfaceTap(proxy) }

                    }
                    .overlay(alignment: .bottom) {
                        if !last && pull > 0 && cursor + 1 < transcript.count {
                            card(transcript[cursor + 1], preview: true)
                                .padding(.horizontal, 18).frame(maxWidth: 660)
                                .opacity(Double(min(1, pullFraction * 1.6)))
                                .scaleEffect(reduceMotion ? 1 : 0.95 + 0.05 * pullFraction, anchor: .bottom)
                                .offset(y: reduceMotion ? 0 : 140 * (1 - pullFraction) - bottom - 8)
                                .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .simultaneousGesture(pullGesture, including: swipe ? .all : .subviews)
                    .coordinateSpace(name: "reader")
                    .onPreferenceChange(BottomEdge.self) { edge in
                        readingHistory = edge > bounds.size.height + bounds.safeAreaInsets.bottom + 40
                    }
                    .onAppear { reveal(proxy, animated: false) }
                    .onChange(of: cursor) { _ in reveal(proxy, animated: true) }
                    .onChange(of: bottom) { _ in reveal(proxy, animated: true) }
                    .onChange(of: large) { _ in if !readingHistory { reveal(proxy, animated: false) } }
                    .ignoresSafeArea(.container, edges: .bottom)
                }
                footer(proxy)
                    .background(GeometryReader { box in
                        Color.clear.preference(key: FooterHeight.self, value: box.size.height)
                    })
                    .onPreferenceChange(FooterHeight.self) { size in
                        if size > 0 && abs(size - footerHeight) > 0.5 { footerHeight = size }
                    }
                    .opacity(readingHistory ? 0 : 1)
                    .allowsHitTesting(!readingHistory).accessibilityHidden(readingHistory)
                if readingHistory {
                    Button { reveal(proxy, animated: true) } label: {
                        Label("К последней реплике", systemImage: "arrow.down")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 18).frame(minHeight: 50).floating()
                    }.buttonStyle(.plain).padding(.bottom, 10)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { header(proxy) }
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
            }.ignoresSafeArea().allowsHitTesting(false)
        }
    }

    private func reveal(_ proxy: ScrollViewProxy, animated: Bool) {
        let id = "reader-end"
        DispatchQueue.main.async {
            withAnimation(animated ? motion : nil) { proxy.scrollTo(id, anchor: .bottom) }
        }
    }

    private func proceed(_ proxy: ScrollViewProxy) {
        if readingHistory { reveal(proxy, animated: true) }
        else { advance() }
    }

    private func portrait(_ id: String) -> some View {
        art("Icons/" + id).resizable().scaledToFill()
            .frame(width: 40, height: 40).clipShape(Circle())
            .background(rose.opacity(0.17), in: Circle()).accessibilityHidden(true)
    }

    private func card(_ bubble: Bubble, preview: Bool = false) -> some View {
        let entry = scenes[bubble.scene].lines[bubble.line]
        let active = preview || (bubble.scene == scene && bubble.line == line)
        let id = portraitsByName[entry.0] ?? "generic"
        let mine = id == "vincent" || id == "vincent_nightmare"
        let fill = mine ? Color(red: 0.33, green: 0.12, blue: 0.22) : ink
        let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if portraits && !mine { portrait(id) }
                Text(entry.0).font(.headline)
                if portraits && mine { portrait(id) }
            }.foregroundStyle(active ? rose : Color.white.opacity(0.78))
             .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
            Text(entry.1).font(large ? .title2 : .body).lineSpacing(4)
                .foregroundStyle(Color.white.opacity(active ? 1 : 0.78))
                .fixedSize(horizontal: false, vertical: true)
            if !preview && bubble.scene < prompts.count && bubble.line == scenes[bubble.scene].lines.count - 1 {
                decision(bubble.scene)
            }
        }
        .padding(.horizontal, 17).padding(.vertical, 14)
        .background(fill.opacity(opaque ? 1 : (active ? 0.92 : 0.78)), in: shape)
        .overlay(shape.strokeBorder(active ? rose.opacity(0.42) : .white.opacity(0.12)))
        .padding(mine ? .leading : .trailing, 42)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .accessibilityElement(children: .contain)
        .modifier(ArrivalMotion(mine: mine, enabled: active && !preview, reduce: reduceMotion))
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
                if Artwork.story == nil {
                    Text("Нет полного пакета сюжета").font(.headline)
                    AssetImport(revision: $revision)
                }
                Button { menu = false; archiveOpen = true } label: {
                    Label("Сюжет · Перевод", systemImage: "text.book.closed").frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).foregroundStyle(rose)
                }
                Button { menu = false; cinemaOpen = true } label: {
                    Label("Аниме · Автопоказ", systemImage: "film").frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                }
                Button { menu = false; boothOpen = true } label: {
                    Label("Исповедальня", systemImage: "questionmark.circle").frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                }
                Divider()
                Text("ДЕМО · " + releaseName).font(.caption.bold()).tracking(2).foregroundStyle(rose)
                Button { toggleMenu() } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(current.name).font(.headline)
                        ProgressView(value: Double(line + 1), total: Double(current.lines.count))
                    }.padding(14).background(rose.opacity(0.13), in: RoundedRectangle(cornerRadius: 16))
                }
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
                            firstSeen = scenes.prefix(n).reduce(0) { $0 + $1.lines.count }; jump(n)
                            panel = nil
                        } label: {
                            HStack {
                                Text(scenes[n].name)
                                Spacer()
                                if scene == n { Image(systemName: "checkmark") }
                            }
                        }.disabled((n > 0 && place < 0) || (n == 2 && time < 0))
                    }
                }
            }.searchable(text: $query, prompt: "Название главы")
        case .branches:
            tree
        case .progress:
            List {
                LabeledContent("Глава", value: "\(scene + 1) из \(scenes.count)")
                LabeledContent("Реплика", value: "\(line + 1) из \(current.lines.count)")
            }
        case .guide:
            List {
                Text("Коснитесь экрана или включите свайп вверх в настройках. Выберите ответ под репликой. Прокрутите вверх, чтобы перечитать диалог. Кнопка внизу вернёт вас к последней реплике. Стрелка вверху отменяет последний шаг.")
                Text("Нажмите большую кнопку с названием главы, чтобы продолжить. Решения можно изменить в меню «Ветки».")
                Text("«Сюжет» открывается при запуске. Чтобы найти нужное место, введите часть реплики. В самом диалоге нажмите на название сцены, чтобы выбрать реплику или поставить закладку.")
                Text("В аниме коснитесь экрана при первой реплике. Если текст отстаёт, нажмите +0,5 с или перейдите к нужной фразе через список. При сворачивании показ приостановится.")
                Text("Демо содержит три вымышленные сцены. Позиция сохраняется на устройстве.")
            }
        case .settings:
            Form {
                Section("Следующая реплика") {
                    Picker("Способ перехода", selection: $swipe) {
                        Text("Касание").tag(false)
                        Text("Свайп вверх").tag(true)
                    }.pickerStyle(.segmented)
                }
                Toggle("Крупный текст", isOn: $large)
                Toggle("Аватары", isOn: $portraits)
                Section("Анимация") {
                    Toggle("Полные анимации", isOn: $fullMotion)
                    Text(systemReduce && !fullMotion ? "Включено уменьшение движения iOS. Меню и реплики плавно появляются." : "Меню выезжает сбоку, а реплики появляются с отскоком.").font(.footnote)
                }
                Section("Версия " + releaseName + " (" + buildNumber + ")") {
                    StoryStatus()
                    AssetImport(revision: $revision)
                    LabeledContent("Фон", value: Artwork.read("Background/background.png") == nil ? "Нет" : "Загружен")
                    LabeledContent("Портреты", value: String(Set(portraitsByName.values).filter { Artwork.read("Icons/" + $0 + ".png") != nil }.count))
                    LabeledContent("Вопросы", value: String(BoothQuestion.all.count))
                }
            }
        }
    }

    private func toggleMenu() { menu.toggle() }
    private func jump(_ n: Int) {
        line = 0
        scene = n
    }
    private func advance() {
        if done { panel = .branches; return }
        if !last { withAnimation(spring) { line += 1 } }
        else if answers[scene] < 0 { return }
        else { jump(scene + 1) }
    }
    private func back() {
        guard cursor > start else { return }
        if line > 0 { withAnimation(motion) { line -= 1 } }
        else if scene > 0 {
            scene -= 1
            line = current.lines.count - 1
        }
    }
}


private struct BoothQuestion: Decodable, Identifiable {
    let id: Int
    let en, ru: [String]
    static var all = load()
    static func load() -> [BoothQuestion] {
        guard let data = Artwork.bytes("Confession/questions.json") else { return [] }
        return ((try? JSONDecoder().decode([BoothQuestion].self, from: data)) ?? []).filter { $0.en.count == 3 && $0.ru.count == 3 }
    }
    static func image(_ name: String) -> Image {
        Image(uiImage: Artwork.read("Confession/" + name + ".webp") ?? UIImage())
    }
}

private struct Confessional: View {
    var picked: ((Int,Int) -> Void)? = nil
    @Binding var isOpen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("reader.fullMotion") private var fullMotion = false
    private var reduce: Bool { reduced && !fullMotion }
    @AppStorage("booth.id") private var number = 3
    @AppStorage("booth.english") private var english = false
    @State private var searching = false
    @State private var search = ""
    @State private var answers = UserDefaults.standard.dictionary(forKey: "booth.answers") as? [String:Int] ?? [:]
    @State private var flips = UserDefaults.standard.stringArray(forKey: "booth.flips") ?? []
    @GestureState private var drag: CGSize = .zero
    private var key: String { String(number) }
    private var q: BoothQuestion? { BoothQuestion.all.first { $0.id == number } }
    private var words: [String] { (english ? q?.en : q?.ru) ?? ["Нет данных", "", ""] }
    private func save(_ index: Int) {
        answers[key] = index
        if let picked {
            picked(number, flips.contains(key) ? 1-index : index)
            isOpen = false
        }
        UserDefaults.standard.set(answers, forKey: "booth.answers")
        UISelectionFeedbackGenerator().selectionChanged()
    }
    private var picker: some View {
        NavigationStack {
            List(BoothQuestion.all.filter { row in
                search.isEmpty || [row.en[0],row.ru[0],String(row.id)].contains { $0.localizedCaseInsensitiveContains(search) }
            }) { row in
                Button {
                    number = row.id
                    searching = false
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(row.en[0])
                        Text("№ \(row.id) · " + row.ru[0]).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if answers[String(row.id)] != nil { Image(systemName: "checkmark") }
                }.foregroundStyle(.primary)
            }.navigationTitle("Исповедальня")
            .searchable(text: $search, prompt: "Поиск на английском или русском")
            .toolbar { Button("Закрыть") { searching = false } }
        }
    }
    private var controls: some View {
        HStack {
            Button { isOpen = false } label: { Image(systemName: "chevron.left").frame(width: 48, height: 48).contentShape(Rectangle()) }.accessibilityLabel("К диалогу")
            Spacer()
            Button { search = ""; searching = true } label: { Image(systemName: "list.bullet").frame(width: 46,height: 46).contentShape(Rectangle()) }.accessibilityLabel("Список вопросов")
            Spacer()
            Button { english.toggle() } label: { Text(english ? "RU" : "EN").frame(width: 46,height: 46).contentShape(Rectangle()) }
            Spacer()
            Button {
                if flips.contains(key) { flips.removeAll { $0 == key } } else { flips.append(key) }
                UserDefaults.standard.set(flips, forKey: "booth.flips")
            } label: { Image(systemName: "arrow.left.arrow.right").frame(width: 46,height: 46).contentShape(Rectangle()) }.accessibilityLabel("Поменять ответы местами")
        }.font(.headline).buttonStyle(.borderless).tint(.white).padding(.horizontal,20).frame(maxWidth: 640, minHeight: 44)
    }
    private func rope(_ side: Int, _ w: CGFloat, _ h: CGFloat, _ threshold: CGFloat) -> some View {
        let index = flips.contains(key) ? 1-side : side
        let active = drag.width == CGFloat(side+1)
        let down = active ? min(threshold * 1.3, drag.height) : 0
        let lit = (active && down >= threshold) || answers[key] == index
        let x = w * (side == 0 ? 0.14 : 0.86)
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(Color(red: 0.36, green: 0.29, blue: 0.07))
                .frame(width: w * 0.025, height: down + 4).position(x: x, y: down/2)
            BoothQuestion.image(side == 0 ? "left" : "right").resizable()
                .frame(width: w * 0.326, height: h * 0.76)
                .brightness(lit ? 0.15 : 0).shadow(color: lit ? .yellow.opacity(0.4) : .clear, radius: 8)
                .position(x: x, y: h * 0.37 + down)
            Text(words[index+1]).font(.system(size: min(w * 0.054, h * 0.028), weight: .bold, design: .monospaced)).italic()
                .foregroundStyle(lit ? Color.yellow : Color.white).shadow(radius: 3)
                .frame(width: w * 0.30, height: h * 0.17).position(x: w * (side == 0 ? 0.31 : 0.69), y: h * 0.37)
        }.frame(width: w, height: h).allowsHitTesting(false)
        .animation(reduce || active ? nil : .spring(response: 0.4, dampingFraction: 0.6), value: down)
    }
    private func stage(_ w: CGFloat, _ h: CGFloat) -> some View {
        let threshold = min(98, max(40, h * 0.102))
        let hint = answers[key] == nil ? (english ? "Pull one down\nto choose" : "Потяните за верёвку,\nчтобы выбрать") : (english ? "Answer saved" : "Ответ сохранён")
        return ZStack {
            rope(0,w,h,threshold)
            rope(1,w,h,threshold)
            ForEach(0..<2, id: \.self) { side in
                let index = flips.contains(key) ? 1-side : side
                Color.clear.frame(width: w * 0.46, height: h * 0.52).contentShape(Rectangle())
                    .position(x: w * (side == 0 ? 0.23 : 0.77), y: h * 0.54)
                    .accessibilityElement().accessibilityLabel(words[index+1]).accessibilityAddTraits(.isButton)
                    .accessibilityAction { save(index) }
            }
            Button { search = ""; searching = true } label: {
                Text(words[0]).font(.system(size: min(w * 0.079,h * 0.04), weight: .bold, design: .monospaced)).italic()
                    .foregroundStyle(Color(red: 1,green: 0,blue: 0.41)).frame(width: w * 0.64, height: h * 0.19)
            }.position(x: w/2,y: h * 0.19)
            Text(drag.height >= threshold ? (english ? "Release" : "Отпустите") : hint)
                .font(.system(size: min(w * 0.076,h * 0.038),weight: .bold,design: .monospaced))
                .shadow(color: .black,radius: 2).shadow(color: .black,radius: 2)
                .frame(width: w * 0.88,height: h * 0.12).position(x: w/2,y: h * 0.89)
        }.frame(width: w,height: h).contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 5).updating($drag) { value,state,_ in
            state = CGSize(width: value.startLocation.x < w/2 ? 1 : 2, height: max(0,value.translation.height))
        }.onEnded { value in
            guard value.translation.height >= threshold, q != nil else { return }
            let side = value.startLocation.x < w/2 ? 0 : 1
            save(flips.contains(key) ? 1-side : side)
        })
        .multilineTextAlignment(.center).minimumScaleFactor(0.32).foregroundStyle(.white)
    }
    var body: some View {
        ZStack(alignment: .top) {
            GeometryReader { geo in
            let h = geo.size.height
            ZStack {
                BoothQuestion.image("bg").resizable().scaledToFill().frame(width: geo.size.width,height: h).clipped()
                LinearGradient(stops: [.init(color: .black,location: 0.23),.init(color: .black.opacity(0.88),location: 0.37),.init(color: .clear,location: 1)],startPoint: .top,endPoint: .bottom)
                stage(min(geo.size.width,h * 0.76),h)
            }
            }.ignoresSafeArea()
            controls.padding(.top, 2).zIndex(2).onAppear { if picked != nil { searching = true } }
        }
        .accessibilityAction(.escape) { isOpen = false }
        .sheet(isPresented: $searching) { picker }
    }
}

// Timed subtitles use seconds relative to the first visible cue.
private struct TimedLine: Decodable {
    let start: Double
    let end: Double
    let text: String
    let speaker: String
    init(_ start: Double, _ end: Double, _ text: String, _ speaker: String = "") {
        self.speaker = speaker
        self.start = start
        self.end = end
        self.text = text
    }
    static let demo = [
        TimedLine(0, 2.8, "Слышишь? Поезд идёт.", "Рин"),
        TimedLine(3.05, 6.3, "Но здесь уже год никто не ездит.", "Винсент"),
        TimedLine(7.4, 9.8, "Смотри, в окне кто-то есть.", "Рин"),
        TimedLine(10.0, 11.6, "Где?", "Винсент"),
        TimedLine(11.8, 14.9, "Во втором вагоне. Видишь?", "Рин"),
        TimedLine(15.5, 17.8, "Подожди…", "Винсент"),
        TimedLine(18.6, 21.1, "Это же мы.", "Винсент"),
        TimedLine(22.4, 26.0, "Тогда кто сейчас стоит на платформе?", "Рин")
    ]
    static func seconds(_ raw: String) -> Double? {
        let parts = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").components(separatedBy: ":")
        if parts.count == 2 { return seconds("00:" + raw) }
        guard parts.count == 3, let h = Int(parts[0]), let m = Int(parts[1]), let s = Double(parts[2]),
              (0...99).contains(h), (0..<60).contains(m), s >= 0, s < 60 else { return nil }
        return Double(h * 3600 + m * 60) + s
    }
    static func parse(_ source: String) throws -> [TimedLine] {
        var rows: [TimedLine] = []
        var block: [String] = []
        let normalized = source.replacingOccurrences(of: "\u{feff}", with: "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        for raw in normalized.components(separatedBy: "\n") + [""] {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if !line.isEmpty { block.append(line); continue }
            guard !block.isEmpty else { continue }
            defer { block.removeAll() }
            if block[0].hasPrefix("WEBVTT") || block[0].hasPrefix("NOTE ") || block[0] == "NOTE" || block[0] == "STYLE" { continue }
            guard let i = block.firstIndex(where: { $0.contains("-->") }) else { throw CocoaError(.fileReadCorruptFile) }
            let parts = block[i].components(separatedBy: "-->")
            guard parts.count == 2, let a = seconds(parts[0]), let finish = parts[1].split(whereSeparator: { $0.isWhitespace }).first, let b = seconds(String(finish)), b > a,
                  i + 1 < block.count, rows.count < 5000 else { throw CocoaError(.fileReadCorruptFile) }
            var text = block.dropFirst(i+1).joined(separator: "\n")
            var speaker = ""
            let pattern = #"^(?:\[([^\]\n]{1,40})\]|<v\s+([^>]+)>|([\p{L}][\p{L} .’'\-]{0,38}):)\s*"#
            if let regex = try? NSRegularExpression(pattern: pattern),
               let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               let match = Range(m.range, in: text), match.upperBound < text.endIndex {
                for k in 1...3 {
                    if let r = Range(m.range(at: k), in: text) { speaker = String(text[r]) }
                }
                text = String(text[match.upperBound...])
            }
            text = text
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            text = text.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { rows.append(TimedLine(a,b,text,speaker)) }
        }
        rows.sort { $0.start < $1.start }
        guard let first = rows.first else { throw CocoaError(.fileReadCorruptFile) }
        return rows.map { TimedLine($0.start-first.start, $0.end-first.start, $0.text, $0.speaker) }
    }
}

private typealias FilmTracks = [String: [String: [TimedLine]]]
private struct FilmOption: Identifiable {
    let id: String
    let lines: [TimedLine]
    let match: Int?
    let name: String
    static func list(_ tracks: FilmTracks, _ language: String, _ query: String, _ titles: [String:String] = [:]) -> [FilmOption] {
        let group = tracks[language] ?? [:]
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var result: [FilmOption] = []
        for key in group.keys.sorted() {
            guard let lines = group[key], !lines.isEmpty else { continue }
            let label = "MOV " + key
            let name = titles[key] ?? ""
            var match: Int?
            if !search.isEmpty && !label.localizedCaseInsensitiveContains(search) &&
                !("MOV" + key).localizedCaseInsensitiveContains(search) && !name.localizedCaseInsensitiveContains(search) {
                match = lines.firstIndex { $0.text.localizedCaseInsensitiveContains(search) || $0.speaker.localizedCaseInsensitiveContains(search) }
                if match == nil { continue }
            }
            result.append(FilmOption(id: label, lines: lines, match: match, name: name))
        }
        return result
    }
    static func step(_ cues: [TimedLine], _ position: Double, _ forward: Bool) -> Double {
        if forward { return cues.first(where: { $0.start > position + 0.04 })?.start ?? cues.last?.start ?? 0 }
        let current = cues.lastIndex(where: { $0.start <= position + 0.04 }) ?? 0
        return current > 0 ? cues[current-1].start : 0
    }
}

private struct FilmPicker: View {
    let tracks: FilmTracks
    let close: () -> Void
    let openSRT: () -> Void
    let choose: (FilmOption, String) -> Void
    @State private var language = "ru"
    @State private var query = ""
    private var options: [FilmOption] {
        var titles = [String:String]()
        for row in Artwork.story?.route ?? [] {
            if let id = row.film { titles[id] = row.title.components(separatedBy: " · ").last ?? "" }
        }
        return FilmOption.list(tracks,language,query,titles)
    }
    private func row(_ option: FilmOption) -> some View {
        Button { choose(option, language) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(option.id).font(.caption.bold().monospacedDigit()).foregroundStyle(rose)
                    Spacer()
                    Text("\(option.lines.count) репл.").font(.caption).foregroundStyle(.secondary)
                }
                if !option.name.isEmpty { Text(option.name).font(.headline) }
                Text(option.lines[option.match ?? 0].text).font(.subheadline).lineLimit(2).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).padding(.vertical,4)
        }.buttonStyle(.plain)
    }
    var body: some View {
        let items = options
        NavigationStack {
            List {
                Picker("Язык", selection: $language) {
                    Text("Русский (\(tracks["ru"]?.count ?? 0))").tag("ru")
                    Text("日本語 (\(tracks["ja"]?.count ?? 0))").tag("ja")
                }.pickerStyle(.segmented)
                if tracks.isEmpty {
                    Text("Откройте настройки и загрузите полный пакет ресурсов.")
                } else if items.isEmpty {
                    Text("Нет совпадений").foregroundStyle(.secondary)
                    Button("Сбросить поиск") { query = "" }
                } else {
                    ForEach(items) { option in row(option) }
                }
                Text("Таймкоды японской дорожки. Имена указаны по контексту.").font(.footnote).foregroundStyle(.secondary)
            }.navigationTitle("Аниме").searchable(text: $query, prompt: "Номер, название, персонаж или фраза")
            .onChange(of: language) { _ in query = "" }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть", action: close) }
                ToolbarItem(placement: .confirmationAction) { Button("SRT / VTT", action: openSRT) }
            }
        }.tint(rose)
    }
}

private struct Cinema: View {
    var initialFilm: String? = nil
    var completedFilm: ((String) -> Void)? = nil
    var initialCue: Int? = nil
    private var tracks: FilmTracks { Artwork.story?.films ?? [:] }
    @State private var picking = false
    @State private var loaded = false
    private func loadFilms() {
        guard !loaded else { return }
        loaded = true
        if let initialFilm, let first = tracks["ru"]?[initialFilm], !first.isEmpty {
            setTrack("MOV " + initialFilm, first, "ru", initialCue)
        }
    }
    private var filmList: some View {
        FilmPicker(tracks: tracks, close: {
            if lines.isEmpty { isOpen = false } else { picking = false }
        }, openSRT: { importing = true }) { item, language in
            setTrack(item.id, item.lines, language, item.match)
        }
    }

    @Binding var isOpen: Bool
    @Environment(\.scenePhase) private var phase
    @State private var lines: [TimedLine] = []
    @State private var title = ""
    @State private var elapsed: Double = 0
    @State private var anchor: Double?
    @State private var base: Double = 0
    @State private var started = false
    @State private var importing = false
    @State private var failed = false
    @State private var wasIdleDisabled = false
    @AppStorage("film.speed") private var rate: Double = 1
    @State private var duration = 0.0
    @State private var showCues = false
    @State private var trackKey: String?
    @State private var bookmark: Double?
    private func remember() {
        guard let trackKey, started else { return }
        if ended { resetBookmark(); return }
        if elapsed > 0 {
            UserDefaults.standard.set(elapsed, forKey: trackKey)
            bookmark = elapsed
        }
    }
    private func resetBookmark() {
        if let trackKey { UserDefaults.standard.removeObject(forKey: trackKey) }
        bookmark = nil
    }
    private func setTrack(_ name: String, _ track: [TimedLine], _ language: String?, _ cue: Int?) {
        remember()
        anchor = nil
        resetBookmark()
        started = false
        picking = false
        lines = track
        title = name
        let length = track.map(\.end).max() ?? 0
        duration = length
        trackKey = language.map { "film." + $0 + "." + name }
        let old = trackKey.map { UserDefaults.standard.double(forKey: $0) } ?? 0
        bookmark = old > 0 && old < length ? old : nil
        let point = cue.flatMap { track.indices.contains($0) ? track[$0].start : nil } ?? 0
        elapsed = point
        base = point
        started = point > 0
    }
    private func step(_ direction: Int) {
        sync()
        seek(FilmOption.step(lines, elapsed, direction > 0))
    }
    private var cueSheet: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Section("Скорость автопоказа") {
                        Picker("Скорость", selection: $rate) {
                            Text("0,75×").tag(0.75)
                            Text("0,9×").tag(0.9)
                            Text("1×").tag(1.0)
                            Text("1,1×").tag(1.1)
                            Text("1,25×").tag(1.25)
                        }.pickerStyle(.segmented)
                        Button("К первой реплике") { reset(); showCues = false }
                    }
                    Section("Нажмите на реплику, затем продолжите показ") {
                        ForEach(lines.indices, id: \.self) { i in
                            let cue = lines[i]
                            Button {
                                started = true
                                seek(cue.start)
                                showCues = false
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(stamp(cue.start) + "  " + cue.speaker).font(.caption.monospacedDigit()).foregroundStyle(rose)
                                    Text(cue.text)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain).id(i)
                             .listRowBackground(cue.start <= elapsed && elapsed < cue.end ? rose.opacity(0.18) : Color.clear)
                        }
                    }
                }.onAppear {
                    if let i = lines.lastIndex(where: { $0.start <= elapsed }), i > 3 { proxy.scrollTo(i, anchor: .center) }
                }
            }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Готово") { showCues = false } }
        }.tint(rose)
    }

    private var playing: Bool { anchor != nil }
    private var ended: Bool { started && elapsed >= duration }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private var visible: [TimedLine] {
        if !started { return Array(lines.prefix(1)) }
        return lines.filter { $0.start <= elapsed && elapsed < $0.end }
    }
    private func sync() {
        guard let anchor else { return }
        elapsed = min(duration, base + (now - anchor) * rate)
        if elapsed >= duration { self.anchor = nil }
    }
    private func toggle() {
        if playing { sync(); anchor = nil; return }
        if ended { elapsed = 0; resetBookmark() }
        started = true
        base = elapsed
        anchor = now
    }
    private func seek(_ position: Double) {
        elapsed = min(duration, max(0, position))
        base = elapsed
        if playing { anchor = ended ? nil : now }
    }
    private func reset() {
        anchor = nil
        started = false
        elapsed = 0
        base = 0
    }
    private func stamp(_ value: Double) -> String {
        String(format: "%02d:%02d", Int(value)/60, Int(value)%60)
    }
    private var status: String {
        if lines.isEmpty { return "Аниме" }
        if !started { return "Первая реплика" }
        if ended { return "Сцена завершена" }
        return playing ? (rate == 1 ? "Автопоказ" : "Автопоказ · " + String(rate) + "×") : "Пауза"
    }
    private func action(_ symbol: String, _ label: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: symbol).font(.headline).frame(width: 46,height: 46).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
    private var top: some View {
        HStack {
            action("chevron.left", initialFilm == nil ? "К списку" : "К диалогу") {
                if initialFilm == nil { remember(); anchor = nil; lines = []; started = false; picking = false }
                else { isOpen = false }
            }
            Spacer()
            Label(status, systemImage: playing ? "play.fill" : (ended ? "checkmark" : "film"))
                .font(.subheadline.weight(.semibold)).foregroundStyle(rose)
            Spacer()
            action("list.bullet", "Реплики и скорость") {
                if playing { sync(); anchor = nil }
                showCues = true
            }.disabled(lines.isEmpty)
        }
    }
    @ViewBuilder private var bottom: some View {
        if !started {
            Text(lines.isEmpty ? "Золотой театр — игровая сцена. Откройте её в разделе «Сюжет»." : "Когда на экране появится первая реплика, коснитесь экрана телефона.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: 350).padding(.horizontal)
            HStack(spacing: 20) {
                Button("Выбрать ролик") { picking = true }.buttonStyle(.bordered)
                if let old = bookmark {
                    Button("С " + stamp(old)) { started = true; seek(old); toggle() }.buttonStyle(.borderedProminent).tint(rose).foregroundStyle(ink)
                } else {
                    Button("Открыть SRT") { importing = true }
                }
            }.frame(minHeight: 44)
        } else if ended {
            HStack(spacing: 24) {
                Button("Ещё раз") { reset() }.buttonStyle(.bordered)
                Button(initialFilm == nil ? "К списку" : "К диалогу") {
                    if initialFilm == nil { reset(); lines = []; picking = false } else { isOpen = false }
                }.buttonStyle(.borderedProminent).tint(rose).foregroundStyle(ink)
            }.controlSize(.large)
        } else {
            if !playing {
                Slider(value: Binding(get: { elapsed }, set: { seek($0) }), in: 0...duration).tint(rose)
                    .accessibilityLabel("Позиция в сцене")
            }
            HStack(spacing: 6) {
                action("backward.end.fill", "Предыдущая реплика") { step(-1) }
                Spacer(minLength: 0)
                Button("−0,5 с") { sync(); seek(elapsed - 0.5) }.frame(minHeight: 46)
                Spacer(minLength: 0)
                action(playing ? "pause.fill" : "play.fill", playing ? "Пауза" : "Продолжить", toggle)
                Spacer(minLength: 0)
                Button("+0,5 с") { sync(); seek(elapsed + 0.5) }.frame(minHeight: 46)
                Spacer(minLength: 0)
                action("forward.end.fill", "Следующая реплика") { step(1) }
            }.font(.subheadline.monospacedDigit()).foregroundStyle(.white.opacity(0.9))
        }
        HStack(spacing: 12) {
            ProgressView(value: elapsed, total: max(duration,0.001)).tint(rose)
            Text(stamp(elapsed) + " / " + stamp(duration)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.padding(.bottom, 8)
    }
    private var player: some View {
        VStack(spacing: 6) {
            top
            if !started { Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            VStack(spacing: 10) {
                if lines.isEmpty {
                    Text(initialFilm == nil ? "Выберите ролик" : "Субтитры к ролику недоступны")
                }
                if ended { Text("Конец сцены") }
                if playing && visible.isEmpty, let next = lines.first(where: { $0.start > elapsed }) {
                    Text("До реплики · " + String(Int(ceil(next.start - elapsed))) + " с").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                ForEach(Array(visible.enumerated()), id: \.offset) { _, cue in
                    if !cue.speaker.isEmpty {
                        Text(cue.speaker).font(.headline.bold()).foregroundStyle(rose)
                    }
                    Text(cue.text)
                }
            }
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .lineSpacing(5).multilineTextAlignment(.center).minimumScaleFactor(0.45)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { if lines.isEmpty { picking = true } else if !ended { toggle() } }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(playing ? "Приостановить" : "Начать показ")
            bottom
        }
        .padding(.horizontal, 20).frame(maxWidth: 740)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [ink,.black,.black,ink],startPoint: .top,endPoint: .bottom).ignoresSafeArea())
        .foregroundStyle(.white).tint(rose)
    }
    var body: some View {
        Group {
            if picking || (initialFilm == nil && lines.isEmpty) { filmList }
            else { player }
        }
        .sheet(isPresented: $showCues) { cueSheet }
        .onChange(of: ended) { finished in
            if finished {
                resetBookmark()
                if let initialFilm, trackKey != nil, title == "MOV " + initialFilm { completedFilm?(title) }
            }
        }
        .onAppear { wasIdleDisabled = UIApplication.shared.isIdleTimerDisabled; loadFilms() }
        .onDisappear { remember(); UIApplication.shared.isIdleTimerDisabled = wasIdleDisabled }
        .onChange(of: playing) { running in UIApplication.shared.isIdleTimerDisabled = running || wasIdleDisabled; if !running { remember() } }
        .onChange(of: phase) { value in if value != .active { sync(); anchor = nil; remember() } }
        .task(id: playing) {
            guard playing else { return }
            while !Task.isCancelled && playing {
                sync()
                do { try await Task.sleep(nanoseconds: 33_000_000) } catch { return }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size < 2000000 else { throw CocoaError(.fileReadTooLarge) }
                let source = try String(contentsOf: url, encoding: .utf8)
                setTrack(url.lastPathComponent, try TimedLine.parse(source), nil, nil)
            } catch { failed = true }
        }
        .alert("Не удалось открыть субтитры", isPresented: $failed) {
            Button("ОК", role: .cancel) {}
        } message: { Text("Выберите SRT или WebVTT в кодировке UTF-8 размером до 2 МБ.") }
    }
}

private struct EventLine: Decodable {
    let key, source, speaker, ru: String
}
private struct EventPage: Decodable, Identifiable {
    let id, title: String
    let lines: [EventLine]
    var choices: [String]? = nil
    var day: Int? = nil
    var start: Bool? = nil
    var gap: Bool? = nil
    var film: String? = nil
    var next: String? = nil
    var left: String? = nil
    var right: String? = nil
}
private struct ReadingPoint: Identifiable {
    let page: EventPage
    let line: Int?
    var id: String { page.id }
    init(_ page: EventPage, _ line: Int? = nil) {
        self.page = page
        self.line = line
    }
    static func locate(_ page: EventPage, _ archive: Bool, _ query: String) -> ReadingPoint? {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if term.isEmpty || page.id.localizedCaseInsensitiveContains(term) ||
            page.title.localizedCaseInsensitiveContains(term) { return ReadingPoint(page) }
        if let n = page.day, ("День " + String(n)).localizedCaseInsensitiveContains(term) { return ReadingPoint(page) }
        let rows = archive ? page.lines : page.lines.filter { !$0.ru.isEmpty }
        if let i = rows.firstIndex(where: {
            $0.ru.localizedCaseInsensitiveContains(term) || $0.source.localizedCaseInsensitiveContains(term) ||
            $0.key.localizedCaseInsensitiveContains(term) || $0.speaker.localizedCaseInsensitiveContains(term)
        }) { return ReadingPoint(page,i) }
        return nil
    }
    static func progress(_ page: EventPage, _ archive: Bool) -> Int? {
        let key = "story." + page.id + (archive ? ".en" : ".ru")
        guard let index = UserDefaults.standard.object(forKey: key) as? Int else { return nil }
        return min(max(0,index),max(0,page.lines.count-1))
    }
}

private struct EventSummary: View {
    let point: ReadingPoint
    let archive: Bool
    private var page: EventPage { point.page }
    private var rows: [EventLine] { archive ? page.lines : page.lines.filter { !$0.ru.isEmpty } }
    private var preview: String {
        let items = rows
        let index = point.line ?? 0
        guard items.indices.contains(index) else { return "" }
        return archive ? items[index].source : items[index].ru
    }
    var body: some View {
        let mark = ReadingPoint.progress(page, archive)
        HStack(spacing: 12) {
            if !archive {
                Image(systemName: page.film != nil ? "film" : (page.left != nil ? "arrow.triangle.branch" : "text.bubble"))
                    .frame(width: 26).foregroundStyle(rose)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(page.title.isEmpty ? page.id : page.title).font(.headline)
                if archive || point.line != nil { Text(preview).font(.subheadline).lineLimit(2) }
                HStack {
                    if let i = point.line { Text("К реплике \(i + 1)") }
                    else if let i = mark { Text("\(i+1) / \(rows.count)") }
                    else { Text("\(rows.count) репл.") }
                    if archive { Text(page.id).lineLimit(1) }
                }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
        }.contentShape(Rectangle()).padding(.vertical,3)
    }
}
private struct EventLibrary: View {
    @Binding var open: Bool
    @State private var importRevision = 0
    private var pages: [EventPage] { Artwork.story?.archive ?? [] }
    private var route: [EventPage] { Artwork.story?.route ?? [] }
    @AppStorage("story.resume") private var resume = ""
    @AppStorage("story.pins") private var pins = ""
    @State private var query = ""
    @State private var index = false
    @State private var selected: ReadingPoint?
    @State private var films = false
    @State private var settings = false
    @AppStorage("reader.swipe") private var swipe = false
    @AppStorage("reader.fullMotion") private var full = false
    @AppStorage("portraits") private var portraits = true
    @AppStorage("largeText") private var large = false
    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var results: [ReadingPoint] {
        (index ? pages : route).compactMap { ReadingPoint.locate($0,index,term) }
    }
    private func row(_ point: ReadingPoint) -> some View {
        Button { selected = point } label: {
            EventSummary(point: point, archive: index)
        }.buttonStyle(.plain).swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("С начала сцены") { selected = ReadingPoint(point.page,0) }.tint(rose)
        }
    }
    private var bookmarked: [EventPage] {
        pins.split(separator:"|").compactMap { id in route.first { $0.id == String(id) } }
    }
    private var decisions: [EventPage] {
        route.filter { $0.left != nil && UserDefaults.standard.object(forKey: "story.choice." + $0.id) != nil }
    }
    private func choice(_ p: EventPage) -> String {
        let key = "story.choice." + p.id
        if let options = p.choices {
            let i = UserDefaults.standard.integer(forKey: key)
            return options.indices.contains(i) ? options[i] : "—"
        }
        guard let info = UserDefaults.standard.array(forKey: key) as? [Int], info.count >= 2,
              let q = BoothQuestion.all.first(where: { $0.id == info[0] }) else { return "—" }
        let answer = info.count >= 3 ? info[2] : info[1]
        let side = info[1] == 0 ? "←" : "→"
        return q.ru[0] + "\n" + side + " " + (answer == 0 ? q.ru[1] : q.ru[2])
    }
    @ViewBuilder private var home: some View {
        if let last = route.first(where: { $0.id == resume }) ?? route.first(where: { $0.start == true }) {
            Section(resume.isEmpty ? "Начать" : "Продолжить") {
                row(ReadingPoint(last))
                Button { films = true } label: { Label("Аниме · Автопоказ", systemImage: "film.stack") }
            }
        }
        if !bookmarked.isEmpty {
            Section("Закладки") { ForEach(bookmarked) { row(ReadingPoint($0)) } }
        }
        Section("По дням") {
            ForEach(route.filter { $0.start == true }.sorted { ($0.day ?? 0) < ($1.day ?? 0) }) { start in
                DisclosureGroup {
                    ForEach(route.filter { $0.day == start.day && !$0.id.hasPrefix("decision/") }) { p in row(ReadingPoint(p)) }
                } label: {
                    HStack {
                        Text("День \(start.day ?? 0)").bold()
                        Spacer()
                        if let now = route.first(where: { $0.id == resume }), now.day == start.day {
                            Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(rose).accessibilityLabel("Текущий день")
                        }
                    }
                }
            }
            DisclosureGroup("Отдельные сцены") {
                ForEach(route.filter { $0.day == nil }) { p in row(ReadingPoint(p)) }
            }
        }
        if !decisions.isEmpty {
            Section {
                DisclosureGroup("История ответов") {
                    ForEach(decisions) { page in
                        Button { selected = ReadingPoint(page,max(0,page.lines.count-1)) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(page.title).font(.caption.bold()).foregroundStyle(rose)
                                Text(choice(page))
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
        Text("Порядок отдельных сцен и имена уточняются. «С пропуском» означает, что часть диалога ещё не переведена. Нажмите название сцены, чтобы перейти к реплике или добавить закладку.")
            .font(.footnote).foregroundStyle(.secondary)
    }
    private var controls: some View {
        NavigationStack {
            Form {
                Section("Чтение") {
                    Toggle("Свайп вверх вместо касания", isOn: $swipe)
                    Toggle("Крупный текст", isOn: $large)
                    Toggle("Аватары", isOn: $portraits)
                    Toggle("Полные анимации", isOn: $full)
                }
                Section("Версия " + releaseName + " (" + buildNumber + ")") {
                    StoryStatus()
                    AssetImport(revision: $importRevision)
                    LabeledContent("Фон", value: Artwork.read("Background/background.png") == nil ? "Нет" : "Загружен")
                    LabeledContent("Портреты", value: String(Set(portraitsByName.values).filter { Artwork.read("Icons/" + $0 + ".png") != nil }.count))
                    LabeledContent("Вопросы", value: String(BoothQuestion.all.count))
                }
            }.navigationTitle("Настройки").toolbar { Button("Готово") { settings = false } }
        }.tint(rose)
    }
    @ViewBuilder private var searchResults: some View {
        let hits = results
        if index { Text("Архив содержит варианты сцен и спойлеры. EVT — порядок реплик внутри события.").font(.footnote).foregroundStyle(.secondary) }
        if hits.isEmpty {
            Text("Совпадений нет")
            Button("Очистить поиск") { query = "" }
        }
        ForEach(hits) { point in row(point) }
    }
    var body: some View {
        NavigationStack {
            List {
                Picker("Режим", selection: $index) {
                    Text("Перевод").tag(false)
                    Text("Архив EN").tag(true)
                }.pickerStyle(.segmented)
                if pages.isEmpty {
                    StoryStatus()
                    AssetImport(revision: $importRevision)
                }
                else if !index && term.isEmpty { home }
                else { searchResults }
            }
            .navigationTitle("Сюжет").searchable(text: $query, prompt: "Сцена, персонаж или реплика")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Демо") { open = false } }
                ToolbarItem(placement: .primaryAction) { Button { settings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Настройки") }
            }
        }.tint(rose)
        .id(importRevision)
        .sheet(isPresented: $settings) { controls }
        .fullScreenCover(isPresented: $films) { Cinema(isOpen: $films) }
        .fullScreenCover(item: $selected) { point in
            StorySession(current: point, archive: index, route: route) { selected = nil }
        }
    }
}
private struct StorySession: View {
    @State var current: ReadingPoint
    let archive: Bool
    let route: [EventPage]
    let close: () -> Void
    @State private var history: [ReadingPoint] = []
    private func jump(_ page: EventPage) {
        history.append(ReadingPoint(current.page,ReadingPoint.progress(current.page,archive)))
        current = ReadingPoint(page)
    }
    private func back() {
        if let prior = history.popLast() { current = prior }
    }
    var body: some View {
        EventReader(page: current.page, archive: archive, route: route, startAt: current.line,
                    jump: jump, previous: history.isEmpty ? nil : back, close: close).id(current.id)
    }
}
private struct EventReader: View {
    let page: EventPage
    let archive: Bool
    let route: [EventPage]
    let startAt: Int?
    let jump: (EventPage) -> Void
    let previous: (() -> Void)?
    @State private var showingLines = false
    @AppStorage("story.pins") private var pins = ""
    private var pinned: Bool { pins.split(separator: "|").contains(Substring(page.id)) }
    private func pin() {
        var ids = pins.split(separator: "|").map(String.init).filter { $0 != page.id }
        if !pinned { ids.insert(page.id, at: 0) }
        pins = ids.joined(separator: "|")
    }
    let close: () -> Void
    @State private var filmFinished = false
    @State private var openedFilm = false
    @State private var didOpen = false
    @State private var topHeight: CGFloat = 54
    @State private var ropes = false
    @State private var movie = false
    @State private var destination: EventPage?
    @State private var footerHeight: CGFloat = 62
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @AppStorage("story.resume") private var resume = ""
    private var following: EventPage? { route.first { $0.id == page.next } }
    private var isQuestion: Bool { page.left != nil && page.right != nil && page.choices == nil }
    private var routeKey: String { "story.choice." + page.id }
    private var nextLabel: String { following?.title ?? "К списку сцен" }
    private func select(_ number: Int, _ side: Int) {
        let target = side == 0 ? page.left : page.right
        destination = route.first { $0.id == target }
        let flipped = UserDefaults.standard.stringArray(forKey: "booth.flips")?.contains(String(number)) == true
        UserDefaults.standard.set([number, side, flipped ? 1-side : side], forKey: routeKey)
    }
    private func showEnd(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            withAnimation(reduced && !full ? nil : .easeOut(duration: 0.22)) {
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
    }

    @AppStorage("reader.swipe") private var swipe = false
    @AppStorage("portraits") private var portraits = true
    @AppStorage("largeText") private var large = false
    @AppStorage("reader.fullMotion") private var full = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var cursor = 0
    @State private var original = false
    @State private var bottom = true
    @State private var canPull: Bool?
    private var key: String { "story." + page.id + (archive ? ".en" : ".ru") }
    private var lines: [EventLine] { archive ? page.lines : page.lines.filter { !$0.ru.isEmpty } }
    private func move(_ delta: Int) {
        if delta == 1 && !archive && isQuestion && cursor == lines.count-1 {
            destination = nil
            ropes = true
            return
        }
        let target = cursor + delta
        guard lines.indices.contains(target) else { return }
        cursor = target
        UserDefaults.standard.set(cursor, forKey: key)
    }
    @ViewBuilder private var inlineAnswers: some View {
        if let choices = page.choices, choices.count == 2 {
            ForEach(0..<2, id: \.self) { n in
                Button {
                    let key = n == 0 ? page.left : page.right
                    if let target = route.first(where: { $0.id == key }) {
                        UserDefaults.standard.set(n,forKey: routeKey)
                        jump(target)
                    }
                } label: {
                    Text(choices[n]).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.bordered).tint(rose)
            }
        }
    }
    private func row(_ item: EventLine, _ active: Bool) -> some View {
        let mine = item.speaker.hasPrefix("Винсент")
        let fill = mine ? Color(red: 0.33,green: 0.12,blue: 0.22) : ink
        let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                if !item.speaker.isEmpty {
                    if portraits {
                        art("Icons/" + (portraitsByName[item.speaker] ?? "generic")).resizable().scaledToFill().frame(width: 38,height: 38).clipShape(Circle())
                    }
                    Text(item.speaker).font(.headline).foregroundStyle(rose)
                }
                if archive { Text(item.key).font(.caption.monospaced()).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
            Text(archive || original ? item.source : item.ru).font(large ? .title2 : .body).fixedSize(horizontal: false,vertical: true)
            .foregroundStyle(.white).lineSpacing(4)
            if active && cursor + 1 == lines.count && !archive { inlineAnswers }
        }.padding(.horizontal,17).padding(.vertical,14)
        .background(fill.opacity(opaque ? 1 : (active ? 0.92 : 0.78)), in: shape)
        .overlay(shape.strokeBorder(active ? rose.opacity(0.42) : .white.opacity(0.12)))
        .padding(mine ? .leading : .trailing, 40)
        .modifier(ArrivalMotion(mine: mine, enabled: active, reduce: reduced && !full))
    }
    private var contents: some View {
        NavigationStack {
            List {
                if !archive {
                    Button { pin() } label: { Label(pinned ? "Убрать закладку" : "Добавить закладку", systemImage: pinned ? "bookmark.fill" : "bookmark") }
                }
                if let previous {
                    Button { showingLines = false; previous() } label: { Label("Предыдущая сцена", systemImage: "chevron.backward.2") }
                }
                ForEach(lines.indices, id: \.self) { i in
                    Button {
                        move(i - cursor)
                        showingLines = false
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(String(i + 1) + "  " + lines[i].speaker).font(.caption.bold()).foregroundStyle(rose)
                            Text(archive || original ? lines[i].source : lines[i].ru).foregroundStyle(.primary)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain).listRowBackground(i == cursor ? rose.opacity(0.18) : Color.clear)
                }
            }.navigationTitle(page.title).navigationBarTitleDisplayMode(.inline)
             .toolbar { Button("Готово") { showingLines = false } }
        }.tint(rose)
    }
    private var header: some View {
        HStack {
            Button(action: close) { Image(systemName: "chevron.left").frame(width: 26,height: 26) }.accessibilityLabel("К списку")
            VStack {
                Text(page.title.isEmpty ? page.id : page.title).font(.headline).lineLimit(2).minimumScaleFactor(0.7)
                HStack(spacing: 5) {
                    if pinned { Image(systemName: "bookmark.fill").foregroundStyle(rose) }
                    Text("\(cursor + 1) / \(lines.count)").monospacedDigit()
                    Image(systemName: "chevron.down")
                }.font(.caption)
            }.frame(maxWidth: .infinity, minHeight: 44).shadow(radius: 3)
             .contentShape(Rectangle()).onTapGesture { showingLines = true }
             .accessibilityAddTraits(.isButton).accessibilityHint("Выбрать реплику или добавить закладку")
            if page.film != nil {
                Button { filmFinished = false; movie = true } label: { Image(systemName: "film") }.accessibilityLabel("Повторить ролик")
            }
            if !archive && page.film == nil { Button(original ? "RU" : "EN") { original.toggle() } }
            Button { if cursor == 0 { previous?() } else { move(-1) } } label: { Image(systemName: "arrow.uturn.backward") }.disabled(cursor == 0 && previous == nil).accessibilityLabel("Назад")
        }.readerControls().padding(.horizontal,12).padding(.vertical,4)
    }
    private var transitionName: String {
        if let n = following?.day, n != page.day { return page.gap == true ? "День \(n) · с пропуском" : "День \(n) · следующая глава" }
        return page.gap == true ? "Далее с пропуском" : "Следующая сцена"
    }
    @ViewBuilder private var footer: some View {
        if cursor + 1 >= lines.count && page.choices != nil {
            Color.clear.frame(height: 8).allowsHitTesting(false)
        } else if cursor + 1 >= lines.count {
            Button {
                if !archive && isQuestion { destination = nil; ropes = true }
                else if !archive, let next = following { jump(next) }
                else { close() }
            } label: {
                VStack(spacing: 3) {
                    if !archive && following != nil { Text(transitionName).font(.caption.bold()) }
                    Text(isQuestion && !archive ? "Выбрать вопрос" : nextLabel).font(.title3.bold()).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }.padding(6)
            }.buttonStyle(.borderedProminent).tint(rose).foregroundStyle(ink).padding(6)
        } else {
            Text(swipe ? "Потяните вверх" : "Коснитесь, чтобы продолжить")
                .font(.subheadline).padding(12).background(.thinMaterial,in: Capsule()).padding(4).allowsHitTesting(false)
        }
    }
    private func transcript(_ proxy: ScrollViewProxy, _ box: GeometryProxy) -> some View {
        let items = lines
        return ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: topHeight + box.safeAreaInsets.top)
                VStack(spacing: 14) {
                    ForEach(0..<min(cursor+1,items.count),id: \.self) { i in row(items[i],i == cursor) }
                }.padding(.horizontal,12).padding(.vertical,12)
                 .frame(maxWidth: .infinity,minHeight: max(0,box.size.height-footerHeight-topHeight),alignment: .top)
                Color.clear.frame(height: footerHeight + box.safeAreaInsets.bottom).id("end")
            }
            .background(GeometryReader { g in Color.clear.preference(key: BottomEdge.self,value: g.frame(in: .named("story")).maxY) })
            .contentShape(Rectangle()).onTapGesture {
                if !bottom { showEnd(proxy) } else if !swipe { move(1) }
            }
        }.coordinateSpace(name: "story")
        .onPreferenceChange(BottomEdge.self) { bottom = $0 <= box.size.height + box.safeAreaInsets.bottom + box.safeAreaInsets.top + 34 }
        .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in
            if canPull == nil { canPull = bottom }
        }.onEnded { drag in
            if swipe && canPull == true && -drag.translation.height > max(55,abs(drag.translation.width)) { move(1) }
            canPull = nil
        })
        .onAppear { showEnd(proxy) }
        .onChange(of: cursor) { _ in showEnd(proxy) }
        .onChange(of: footerHeight) { _ in showEnd(proxy) }
        .onChange(of: original) { _ in if bottom { showEnd(proxy) } }
        .onChange(of: box.size) { _ in if bottom { showEnd(proxy) } }
        .ignoresSafeArea(.container, edges: .vertical)
    }
    var body: some View {
        ZStack(alignment: .top) {
            ScrollViewReader { proxy in
                ZStack(alignment: .bottom) {
                    GeometryReader { box in transcript(proxy,box) }
                    footer.background(GeometryReader { g in Color.clear.preference(key: FooterHeight.self,value: g.size.height) })
                        .onPreferenceChange(FooterHeight.self) { if $0 > 0 && abs(footerHeight-$0) > 0.5 { footerHeight = $0 } }
                        .opacity(bottom || cursor+1 >= lines.count ? 1 : 0).allowsHitTesting(cursor+1 >= lines.count).accessibilityHidden(!bottom && cursor+1 < lines.count)
                    if !bottom && cursor+1 < lines.count {
                        Button { showEnd(proxy) } label: { Image(systemName:"arrow.down").padding(12).background(.regularMaterial,in: Circle()) }
                        .accessibilityLabel("К последней реплике").padding(6)
                    }
                }
            }
            header.background(GeometryReader { g in
                Color.clear.preference(key: FooterHeight.self,value: g.size.height)
            }).onPreferenceChange(FooterHeight.self) { if $0 > 0 && abs(topHeight-$0) > 0.5 { topHeight = $0 } }
            .padding(.horizontal,6)
        }.foregroundStyle(.white).background {
            GeometryReader { box in
                art("Background/background").resizable().scaledToFill().frame(width: box.size.width,height: box.size.height).clipped()
                    .overlay(LinearGradient(colors: [.black.opacity(0.48),.clear,.black.opacity(0.4)],startPoint: .top,endPoint: .bottom))
            }.ignoresSafeArea().allowsHitTesting(false)
        }.sheet(isPresented: $showingLines) { contents }
        .onAppear {
            guard !didOpen else { return }
            didOpen = true
            cursor = min(max(0,startAt ?? UserDefaults.standard.integer(forKey:key)),max(0,lines.count-1))
            UserDefaults.standard.set(cursor, forKey: key)
            if !archive { resume = page.id }
            if page.film != nil && !openedFilm {
                openedFilm = true
                movie = true
            }
        }
        .fullScreenCover(isPresented: $movie, onDismiss: {
            if page.film != nil && filmFinished { move(lines.count - 1 - cursor) }
        }) { Cinema(initialFilm: page.film, completedFilm: { name in filmFinished = name == "MOV " + (page.film ?? "") }, initialCue: startAt, isOpen: $movie) }
        .fullScreenCover(isPresented: $ropes,onDismiss: {
            if let target = destination { jump(target) }
        }) { Confessional(picked: select, isOpen: $ropes) }
    }
}
