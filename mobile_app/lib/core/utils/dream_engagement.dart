/// "Dream Bank" etkileşim ve günlük keşif yardımcıları (%100 cihaz içi).
class ExplorerRank {
  const ExplorerRank({
    required this.titleTr,
    required this.subtitleTr,
    required this.badgeLabel,
    required this.currentCount,
    required this.nextThreshold,
    required this.progress,
    required this.uniqueTopicCount,
  });

  final String titleTr;
  final String subtitleTr;
  final String badgeLabel;
  final int currentCount;
  final int? nextThreshold;
  final double progress;
  final int uniqueTopicCount;
}

/// Takvim gününe göre deterministik şekilde aynı tarihte hep aynı tarihsel
/// rüya ID'sini (0..dreamCount-1) seçer.
int pickDailyDreamId({
  required int dreamCount,
  DateTime? now,
}) {
  if (dreamCount <= 0) return 0;
  final dt = now ?? DateTime.now();
  final date = DateTime(dt.year, dt.month, dt.day);
  final dayOfYear = date.difference(DateTime(date.year, 1, 1)).inDays + 1;
  final seed = date.year * 1000 + dayOfYear;
  final mixed = (seed * 2654435761) & 0x7fffffff;
  return mixed % dreamCount;
}

/// Kullanıcının günlüğündeki rüya ve keşfettiği benzersiz arketip sayısına göre
/// kozmik keşif rütbesini hesaplar.
ExplorerRank computeExplorerRank({
  required int dreamCount,
  required int uniqueTopicCount,
}) {
  if (dreamCount <= 0) {
    return ExplorerRank(
      titleTr: 'Kozmos Misafiri',
      subtitleTr: 'İlk rüyanı kaydet ve Yıldız Yolcusu rozetini aç',
      badgeLabel: 'SEVİYE 0',
      currentCount: 0,
      nextThreshold: 1,
      progress: 0.0,
      uniqueTopicCount: uniqueTopicCount,
    );
  }
  if (dreamCount < 3) {
    return ExplorerRank(
      titleTr: 'Yıldız Yolcusu',
      subtitleTr: 'Zaman Kaşifi rütbesine ${3 - dreamCount} rüya kaldı',
      badgeLabel: 'SEVİYE 1',
      currentCount: dreamCount,
      nextThreshold: 3,
      progress: (dreamCount / 3.0).clamp(0.0, 1.0),
      uniqueTopicCount: uniqueTopicCount,
    );
  }
  if (dreamCount < 7) {
    return ExplorerRank(
      titleTr: 'Zaman Kaşifi',
      subtitleTr: 'Rüya Arşivcisi rütbesine ${7 - dreamCount} rüya kaldı',
      badgeLabel: 'SEVİYE 2',
      currentCount: dreamCount,
      nextThreshold: 7,
      progress: (dreamCount / 7.0).clamp(0.0, 1.0),
      uniqueTopicCount: uniqueTopicCount,
    );
  }
  if (dreamCount < 15) {
    return ExplorerRank(
      titleTr: 'Rüya Arşivcisi',
      subtitleTr: 'Kozmik Kâhin rütbesine ${15 - dreamCount} rüya kaldı',
      badgeLabel: 'SEVİYE 3',
      currentCount: dreamCount,
      nextThreshold: 15,
      progress: (dreamCount / 15.0).clamp(0.0, 1.0),
      uniqueTopicCount: uniqueTopicCount,
    );
  }
  return ExplorerRank(
    titleTr: 'Kozmik Kâhin',
    subtitleTr: 'En yüksek Dream Bank rütbesine ulaştın!',
    badgeLabel: 'ZİRVE',
    currentCount: dreamCount,
    nextThreshold: null,
    progress: 1.0,
    uniqueTopicCount: uniqueTopicCount,
  );
}
