/// Qurilmada ishlaydigan kontent filtri — xavfsiz brauzer uchun.
///
/// Boshqa ilovalardagi shaxsiy yozishmalarni O'QIMAYDI. Faqat shu ilovaning
/// xavfsiz brauzerida ochilgan sayt manzili va sahifa matnini tekshiradi.
class FilterHit {
  const FilterHit(this.category, this.risk, this.title);
  final String category; // SafetyAlert kategoriyasi
  final String risk; // low | medium | high
  final String title;
}

class ContentFilter {
  // Ochiq 18+ domenlar (qisman ro'yxat; sahifa matni ham alohida tekshiriladi).
  static const _adultDomains = <String>{
    'pornhub', 'xvideos', 'xnxx', 'xhamster', 'redtube', 'youporn', 'brazzers',
    'onlyfans', 'chaturbate', 'stripchat', 'bongacams', 'livejasmin', 'rule34',
    'hentai', 'nhentai', 'spankbang', 'porn', 'xxx', 'sex.com',
  };
  static const _gamblingDomains = <String>{
    '1xbet', 'melbet', 'parimatch', 'betway', 'mostbet', 'casino', 'bet365', 'pin-up',
  };

  // Sahifa matnidagi aniq (yuqori xavf) belgilar.
  static const _adultWords = <String>[
    'porn', 'xxx', 'hardcore', 'nude sex', 'explicit sex', 'blowjob', 'anal sex',
  ];
  static const _selfHarmWords = <String>[
    'how to kill myself', 'suicide method', 'ways to die', 'self harm tips',
  ];
  static const _drugWords = <String>['buy cocaine', 'buy heroin', 'order mdma', 'buy weed online'];

  /// URL bo'yicha tez tekshiruv (sahifa yuklanishidan oldin — bloklash uchun).
  static FilterHit? checkUrl(String url) {
    final u = url.toLowerCase();
    final host = Uri.tryParse(u)?.host ?? u;
    for (final d in _adultDomains) {
      if (host.contains(d)) return const FilterHit('adult_content', 'high', '18+ sayt');
    }
    for (final d in _gamblingDomains) {
      if (host.contains(d)) return const FilterHit('gambling', 'medium', 'Qimor sayti');
    }
    return null;
  }

  /// Sahifa matni bo'yicha chuqurroq tekshiruv (yuklangandan keyin).
  static FilterHit? checkText(String text) {
    final t = text.toLowerCase();
    int count(List<String> words) => words.where(t.contains).length;

    if (count(_selfHarmWords) > 0) {
      return const FilterHit('self_harm', 'high', "O'z-o'ziga zarar bilan bog'liq kontent");
    }
    if (count(_drugWords) > 0) {
      return const FilterHit('drugs', 'high', 'Giyohvand moddalar bilan bog\'liq kontent');
    }
    final adult = count(_adultWords);
    if (adult >= 2) {
      return const FilterHit('adult_content', 'high', '18+ kontent aniqlandi');
    }
    if (adult == 1) {
      return const FilterHit('adult_content', 'medium', 'Ehtimoliy 18+ kontent');
    }
    return null;
  }
}
