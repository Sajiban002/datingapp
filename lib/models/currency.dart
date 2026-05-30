/// Валюты приложения для отображения цен.
///
/// Базовые цены в каталоге заданы в рублях (RUB). Здесь хранятся курсы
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

  /// Сколько единиц валюты в одном рубле (курс пересчёта из RUB).
  double get perRub {
    switch (this) {
      case AppCurrency.kzt:
        return 5.6;
      case AppCurrency.usd:
        return 0.011;
      case AppCurrency.rub:
        return 1.0;
    }
  }

  /// Пересчитывает цену из рублей в выбранную валюту (целое).
  int convert(int rubPrice) => (rubPrice * perRub).round();

  /// Форматирует цену из рублей: «1 674 ₸», «$26», «299 ₽».
  String format(int rubPrice) {
    final value = convert(rubPrice);
    final grouped = _group(value);
    // Для доллара символ ставим слева, для рубля/тенге — справа.
    return this == AppCurrency.usd ? '$symbol$grouped' : '$grouped $symbol';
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
