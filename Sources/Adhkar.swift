import SwiftUI

struct Dhikr: Equatable {
    enum When { case any, morning, evening, morningAndEvening }
    let text: String
    let source: String
    /// Only set where the narration itself gives a number.
    var target: Int?
    var when = When.any
}

/// Shown whenever a new task is about to be added.
let tawakkul = Dhikr(text: "حَسْبِيَ اللَّهُ لَا إِلَهَ إِلَّا هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ", source: "التوبة ١٢٩")

/// To add your own, add a line here and rebuild.
let adhkar: [Dhikr] = [
    Dhikr(text: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ", source: "متفق عليه"),
    Dhikr(text: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", source: "متفق عليه", target: 100),
    Dhikr(text: "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", source: "متفق عليه", target: 100),
    Dhikr(text: "سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ", source: "رواه مسلم"),
    Dhikr(text: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ", source: "متفق عليه"),
    Dhikr(text: "أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ", source: "رواه البخاري"),
    Dhikr(text: "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ", source: "الصلاة على النبي ﷺ"),
    tawakkul,
    Dhikr(text: "رَبِّ اشْرَحْ لِي صَدْرِي وَيَسِّرْ لِي أَمْرِي", source: "طه ٢٥–٢٦"),
    Dhikr(text: "رَبِّ زِدْنِي عِلْمًا", source: "طه ١١٤"),
    Dhikr(text: "اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ وَشُكْرِكَ وَحُسْنِ عِبَادَتِكَ", source: "رواه أبو داود"),
    Dhikr(text: "يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ", source: "رواه الترمذي"),
    Dhikr(text: "اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ", source: "أذكار الصباح · الترمذي", when: .morning),
    Dhikr(text: "اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا، وَرِزْقًا طَيِّبًا، وَعَمَلًا مُتَقَبَّلًا", source: "أذكار الصباح · ابن ماجه", when: .morning),
    Dhikr(text: "اللَّهُمَّ بِكَ أَمْسَيْنَا، وَبِكَ أَصْبَحْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ الْمَصِيرُ", source: "أذكار المساء · الترمذي", when: .evening),
    Dhikr(text: "بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ", source: "أذكار الصباح والمساء · أبو داود", target: 3, when: .morningAndEvening),
]

@MainActor
final class DhikrModel: ObservableObject {
    @Published private(set) var current: Dhikr
    @Published private(set) var count = 0
    private let store: Store

    init(store: Store) {
        self.store = store
        current = Self.pool().randomElement()!
    }

    static func pool(hour: Int = Calendar.current.component(.hour, from: Date())) -> [Dhikr] {
        let morning = (4..<11).contains(hour), evening = (15..<22).contains(hour)
        return adhkar.filter {
            switch $0.when {
            case .any: true
            case .morning: morning
            case .evening: evening
            case .morningAndEvening: morning || evening
            }
        }
    }

    func next() {
        current = Self.pool().filter { $0 != current }.randomElement() ?? current
        count = 0
    }

    func say() {
        if let t = current.target, count >= t { return next() }
        count += 1
        store.addDhikr()
        if count == current.target { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
    }
}
