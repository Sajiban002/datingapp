/// Валюты приложения для отображения цен.
///
/// Базовые цены в каталоге заданы в тенге (KZT). Здесь хранятся курсы
/// пересчёта и форматирование. Курсы приблизительные — для реального продукта
/// их стоит подтягивать с сервера.
enum AppCurrency { kzt, usd, rub }

extension AppCurrencyX on AppCurrency {
  /// Код валюты (ISO-подобный).
  String get code {
    switch (this) {
      case AppCurrency.kzt:
        return 'KZT';
      case AppCurrency.usd:
        return 'USD';
      case AppCurrency.rub:
        return 'RUB';
    }
  }

  /// Символ валюты.
  String get symbol {
    switch (this) {
      case AppCurrency.kzt:
        return '₸';
      case AppCurrency.usd:
        return '\$';
      case AppCurrency.rub:
        return '₽';
    }
  }

  /// Сколько единиц валюты в одном тенге (курс пересчёта из KZT).
  double get perKzt {
    switch (this) {
      case AppCurrency.kzt:
        return 1.0;
      case AppCurrency.rub:
        return 0.18; // 1 ₽ ≈ 5,6 ₸
      case AppCurrency.usd:
        return 0.0019; // 1 $ ≈ 526 ₸
    }
  }

  /// Пересчитывает цену из тенге в выбранную валюту (целое).
  int convert(int kztPrice) => (kztPrice * perKzt).round();

  /// Форматирует цену из тенге: «799 ₸», «\$1.52», «143 ₽».
  String format(int kztPrice) {
    // Для доллара показываем два знака после запятой (цены небольшие).
    if (this == AppCurrency.usd) {
      final usd = kztPrice * perKzt;
      return '$symbol${usd.toStringAsFixed(2)}';
    }
    final grouped = _group(convert(kztPrice));
    return '$grouped $symbol';
  }

  static String _group(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i != 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}
