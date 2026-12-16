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
    case scenes = "Выбор главы", branches = "Ветки", progress = "Прогресс", guide = "Как пользоваться", settings = "Настройки"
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

    @State private var readingHistory = false
    private var cursor: Int { scenes.prefix(scene).reduce(line) { $0 + $1.lines.count } }
    private var start: Int { min(max(0, firstSeen), cursor) }
    private var arrival: AnyTransition {
        reduceMotion ? .identity : .asymmetric(
            insertion: .offset(y: 64).combined(with: .scale(scale: 0.94, anchor: .bottom)), removal: .opacity)
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            NavigationStack {
                reader
                    .toolbar(.hidden, for: .navigationBar)
            }
            .simultaneousGesture(pullGesture)
            .onChange(of: dragging) { active in
                if !active {
                    DispatchQueue.main.async {
                        if !dragging { eligible = nil; withAnimation(spring) { pull = 0 } }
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
        if readingHistory { reveal(proxy, animated: true) }
        else if !last { advance() }
    }

    private func header(_ proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 0) {
            Button { toggleMenu() } label: {
                Image(systemName: "line.3.horizontal").frame(width: 46, height: 46).floating()
            }.accessibilityLabel("Меню")
            VStack(spacing: 2) {
                Text("ГЛАВА 0\(scene + 1) / 03").font(.caption2.bold()).tracking(1.3).foregroundStyle(rose)
                Text(current.name).font(.headline).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity, minHeight: 50)
             .contentShape(Rectangle()).onTapGesture { surfaceTap(proxy) }
            Button { back() } label: {
                Image(systemName: "arrow.uturn.backward").frame(width: 46, height: 46).floating()
            }.disabled(cursor == start).accessibilityLabel("Предыдущая реплика")
        }.buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 4)
         .background(Color.clear.contentShape(Rectangle()).onTapGesture { surfaceTap(proxy) })
    }

    private var reader: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header(proxy)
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
                        .contentShape(Rectangle())
                        .onTapGesture { surfaceTap(proxy) }
                        .animation(swipe ? spring : motion, value: cursor)
                    }
                    .overlay(alignment: .bottom) {
                        if !last && pull > 0 && cursor + 1 < transcript.count {
                            card(transcript[cursor + 1], preview: true)
                                .padding(.horizontal, 18).frame(maxWidth: 660)
                                .opacity(Double(min(1, pullFraction * 1.6)))
                                .scaleEffect(reduceMotion ? 1 : 0.95 + 0.05 * pullFraction, anchor: .bottom)
                                .offset(y: reduceMotion ? 0 : 140 * (1 - pullFraction) - 8)
                                .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }.clipped()
                    .coordinateSpace(name: "reader")
                    .onPreferenceChange(BottomEdge.self) { edge in
                        readingHistory = edge > bounds.size.height + 40
                    }
                    .onAppear { reveal(proxy, animated: false) }
                    .onChange(of: cursor) { _ in reveal(proxy, animated: true) }
                }
                if last && !done && !readingHistory && answers[scene] < 0 {
                    Text("Выберите ответ под вопросом").font(.subheadline)
                        .padding(14).floating().padding(.bottom, 10)
                } else if last && !done && !readingHistory {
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
                } else if swipe && !readingHistory && !last {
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
                    .accessibilityLabel("Следующая реплика")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { if !last { advance() } }
                } else if !readingHistory && !last {
                    Text("Коснитесь экрана, чтобы продолжить")
                        .font(.subheadline.weight(.medium)).shadow(radius: 4)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .contentShape(Rectangle())
                        .onTapGesture { surfaceTap(proxy) }
                        .accessibilityAction { surfaceTap(proxy) }
                } else {
                    Button { proceed(proxy) } label: {
                        Label(readingHistory ? "К последней реплике" : hint,
                              systemImage: readingHistory ? "arrow.down" : (done ? "arrow.triangle.branch" : "hand.tap"))
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 18).frame(minHeight: 50).floating()
                    }.buttonStyle(.plain).padding(.bottom, 10)
                }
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
                        Text("Текущая глава").font(.caption).foregroundStyle(.secondary)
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
            }
        }
    }

    private func toggleMenu() { withAnimation(motion) { menu.toggle() } }
    private func jump(_ n: Int) {
        line = 0
        scene = n
    }
    private func advance() {
        if done { panel = .branches; return }
        if !last { line += 1 }
        else if answers[scene] < 0 { return }
        else { jump(scene + 1) }
    }
    private func back() {
        guard cursor > start else { return }
        if line > 0 { line -= 1 }
        else if scene > 0 {
            scene -= 1
            line = current.lines.count - 1
        }
    }
}

