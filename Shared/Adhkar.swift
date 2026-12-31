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

/// The one on the floating counter, except on Friday.
let istighfar = Dhikr(text: "أَسْتَغْفِرُ اللَّهَ", source: "رواه مسلم")

/// Takes over the floating counter from maghrib on Thursday until maghrib on Friday.
let salawat = Dhikr(text: "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ", source: "الصلاة على النبي ﷺ")

/// To add your own, add a line here and rebuild.
let adhkar: [Dhikr] = [
    Dhikr(text: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ", source: "متفق عليه"),
    Dhikr(text: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", source: "متفق عليه", target: 100),
    Dhikr(text: "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", source: "متفق عليه", target: 100),
    Dhikr(text: "سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ", source: "رواه مسلم"),
    Dhikr(text: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ", source: "متفق عليه"),
    Dhikr(text: "أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ", source: "رواه البخاري"),
    istighfar,
    Dhikr(text: "أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ الَّذِي لَا إِلَهَ إِلَّا هُوَ الْحَيَّ الْقَيُّومَ وَأَتُوبُ إِلَيْهِ", source: "رواه الترمذي"),
    salawat,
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

extension Dhikr {
    static func pool(hour: Int) -> [Dhikr] {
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

    /// The widget's dhikr for a given hour. The same hour always gives the same one, so redrawing never swaps it.
    static func hourly(_ d: Date) -> Dhikr {
        let list = pool(hour: Calendar.current.component(.hour, from: d))
        return list[Int(d.timeIntervalSinceReferenceDate / 3600) * 7 % list.count]
    }
}
