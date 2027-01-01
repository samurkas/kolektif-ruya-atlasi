/// Türkçe arayüz metin ve sayı biçimlendirme yardımcıları.
String formatTrInt(int n) {
  final isNeg = n < 0;
  final s = n.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final revIdx = s.length - i;
    if (i > 0 && revIdx % 3 == 0) {
      buf.write('.');
    }
    buf.write(s[i]);
  }
  return isNeg ? '-$buf' : buf.toString();
}

String capitalizeTr(String s) {
  final trimmed = s.trimLeft();
  if (trimmed.isEmpty) return s;
  final first = trimmed[0];
  final upper = switch (first) {
    'i' => 'İ',
    'ı' => 'I',
    _ => first.toUpperCase(),
  };
  return '$upper${trimmed.substring(1)}';
}

String lowercaseLeadWordTr(String s) {
  final trimmed = s.trimLeft();
  if (trimmed.isEmpty) return s;
  final first = trimmed[0];
  final lower = switch (first) {
    'İ' => 'i',
    'I' => 'ı',
    _ => first.toLowerCase(),
  };
  return '$lower${trimmed.substring(1)}';
}
