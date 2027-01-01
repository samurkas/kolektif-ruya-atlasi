/// DreamBank tarihsel kohort bitmask sabitleri (`uint16`).
///
/// `data/series_personas.json` ve Colab notebook'ları ile birebir aynı değerler.
class CohortFlags {
  CohortFlags._();

  static const int warVeterans = 1 << 0; // 1
  static const int blindDreamers = 1 << 1; // 2
  static const int longitudinal40Yr = 1 << 2; // 4
  static const int studentsYouth = 1 << 3; // 8
  static const int scientistsArtists = 1 << 4; // 16
  static const int generalNorms = 1 << 5; // 32

  static const int allMask =
      warVeterans |
      blindDreamers |
      longitudinal40Yr |
      studentsYouth |
      scientistsArtists |
      generalNorms; // 63

  static const List<CohortChipDef> filterChips = [
    CohortChipDef(mask: allMask, labelTr: 'Tümü', shortTr: 'Tümü'),
    CohortChipDef(mask: warVeterans, labelTr: 'Savaş & Gaziler', shortTr: 'Savaş Gazileri'),
    CohortChipDef(mask: blindDreamers, labelTr: 'Görme Engelliler', shortTr: 'Görme Engelliler'),
    CohortChipDef(mask: longitudinal40Yr, labelTr: '40+ Yıllık Günlükler', shortTr: '40+ Yıl'),
    CohortChipDef(mask: studentsYouth, labelTr: 'Öğrenciler & Gençler', shortTr: 'Öğrenciler'),
    CohortChipDef(mask: scientistsArtists, labelTr: 'Bilim & Sanat', shortTr: 'Bilim & Sanat'),
  ];

  static String describeFlags(int flags) {
    final labels = <String>[];
    if ((flags & warVeterans) != 0) labels.add('Savaş & Gaziler');
    if ((flags & blindDreamers) != 0) labels.add('Görme Engelli');
    if ((flags & longitudinal40Yr) != 0) labels.add('40+ Yıllık Günlük');
    if ((flags & studentsYouth) != 0) labels.add('Öğrenci / Genç');
    if ((flags & scientistsArtists) != 0) labels.add('Bilim & Sanat');
    if (labels.isEmpty && (flags & generalNorms) != 0) {
      labels.add('Tarihsel Arşiv');
    }
    return labels.join(' · ');
  }
}

class CohortChipDef {
  const CohortChipDef({
    required this.mask,
    required this.labelTr,
    required this.shortTr,
  });

  final int mask;
  final String labelTr;
  final String shortTr;
}

class EmotionAxes {
  EmotionAxes._();

  static const List<String> keys = [
    'korku_kaygi',
    'hayret_merak',
    'huzun_ozlem',
    'ofke_catisma',
    'huzur_nese',
  ];

  static const Map<String, String> labelsTr = {
    'korku_kaygi': 'Korku / Kaygı',
    'hayret_merak': 'Hayret / Merak',
    'huzun_ozlem': 'Hüzün / Özlem',
    'ofke_catisma': 'Öfke / Çatışma',
    'huzur_nese': 'Huzur / Neşe',
  };
}
