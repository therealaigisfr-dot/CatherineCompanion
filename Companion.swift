import SwiftUI

@main
struct Companion: App {
    var body: some Scene { WindowGroup { Reader() } }
}

struct Reader: View {
    @AppStorage("sampleLine") private var index = 0
    @State private var search = ""
    private let lines = ["За окном зажглись первые фонари.", "На столе лежала записка.", "На обороте был всего один вопрос."]
    private let questions = ["Where should we meet?", "When should we leave?"]
    private let translations = ["Где встретимся?", "Когда отправимся?"]
    private let choices = [["У моста", "В парке"], ["Сейчас", "Утром"]]
    @State private var selected: Int?
    @State private var answer: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("ДЕМО   /   ВЕЧЕР").font(.caption.bold()).tracking(3).foregroundStyle(.pink)
                    if lines.indices.contains(index) {
                        Text(lines[index]).font(.largeTitle.bold())
                        Button("Далее") { index += 1 }.buttonStyle(.borderedProminent)
                    } else if let q = selected {
                        Text(translations[q]).font(.title.bold())
                        ForEach(choices[q], id: \.self) { item in
                            Button(item) { answer = item }.buttonStyle(.bordered)
                        }
                        if let answer { Text("Выбрано — " + answer) }
                        Button("К вопросам") { selected = nil; answer = nil }
                    } else {
                        Text("Выберите вопрос с экрана").font(.title.bold())
                        TextField("Поиск на английском", text: $search).textFieldStyle(.roundedBorder)
                        ForEach(questions.indices, id: \.self) { q in
                            if search.isEmpty || questions[q].localizedCaseInsensitiveContains(search) {
                                Button(questions[q]) { selected = q }.buttonStyle(.bordered)
                            }
                        }
                    }
                    Divider()
                    Button("Сначала") { index = 0; selected = nil; answer = nil; search = "" }
                }.padding(28).frame(maxWidth: 640, alignment: .leading)
            }
            .navigationTitle("Catherine Companion")
        }.tint(.pink).preferredColorScheme(.dark)
    }
}

