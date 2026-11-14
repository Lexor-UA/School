import 'package:intl/intl.dart';

/// Утиліта для мультивалютного форматування (UAH ₴, EUR €, PLN zł, USD $, GBP £, CHF, CZK Kč тощо).
class CurrencyFormatter {
  CurrencyFormatter._();

  static final Map<String, ({String code, String symbol})> _branchCurrencies = {
    'kyiv': (code: 'UAH', symbol: '₴'),
    'vienna': (code: 'EUR', symbol: '€'),
  };

  /// Реєстрація валюти для динамічної філії (3+ локації).
  static void registerBranchCurrency(
    String branchId, {
    required String currencyCode,
    String? currencySymbol,
  }) {
    final key = branchId.trim().toLowerCase();
    if (key.isEmpty) return;
    final cleanCode = currencyCode.trim().isNotEmpty ? currencyCode.trim().toUpperCase() : 'UAH';
    final cleanSym = (currencySymbol != null && currencySymbol.trim().isNotEmpty)
        ? currencySymbol.trim()
        : symbolForCode(cleanCode);
    _branchCurrencies[key] = (code: cleanCode, symbol: cleanSym);
  }

  /// Видалення зареєстрованої валюти динамічної філії.
  static void removeBranchCurrency(String branchId) {
    final key = branchId.trim().toLowerCase();
    if (key != 'kyiv' && key != 'vienna') {
      _branchCurrencies.remove(key);
    }
  }

  /// Форматування суми з розділювачем тисяч та відповідним символом валюти.
  /// Наприклад: 124500, 'UAH', '₴' -> '124 500 ₴'
  ///            14850, 'EUR', '€' -> '14 850 €'
  ///            4200, 'PLN', 'zł' -> '4 200 zł'
  static String format(
    num amount, {
    String currencyCode = 'UAH',
    String? currencySymbol,
    bool showDecimalsIfZero = false,
  }) {
    final symbol = (currencySymbol != null && currencySymbol.trim().isNotEmpty)
        ? currencySymbol.trim()
        : symbolForCode(currencyCode);
    final numberFormat = NumberFormat('#,##0${showDecimalsIfZero ? '.00' : ''}', 'uk_UA');
    final formattedNumber = numberFormat
        .format(amount)
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u202F', ' ')
        .replaceAll(',', ' ');

    return '$formattedNumber $symbol';
  }

  /// Форматування суми відповідно до зареєстрованої філії ('kyiv' -> UAH ₴, 'vienna' -> EUR €, тощо).
  static String formatForBranch(num amount, String branchId) {
    final entry = _branchCurrencies[branchId.trim().toLowerCase()];
    if (entry != null) {
      return format(amount, currencyCode: entry.code, currencySymbol: entry.symbol);
    }
    if (branchId.trim().toLowerCase() == 'vienna') {
      return format(amount, currencyCode: 'EUR', currencySymbol: '€');
    }
    return format(amount, currencyCode: 'UAH', currencySymbol: '₴');
  }

  /// Мультивалютний вивід для режиму «All locations» (без некоректного додавання сум).
  /// Наприклад: "124 500 ₴ • 14 850 €"
  static String formatDual({
    required num kyivAmount,
    required num viennaAmount,
    String separator = ' • ',
  }) {
    final kyivFormatted = formatForBranch(kyivAmount, 'kyiv');
    final viennaFormatted = formatForBranch(viennaAmount, 'vienna');
    return '$kyivFormatted$separator$viennaFormatted';
  }

  /// Мультивалютний вивід для довільної кількості філій (2, 3 і більше локацій) без змішування валют.
  static String formatMulti(
    Iterable<({num amount, String currencyCode, String? currencySymbol})> items, {
    String separator = ' • ',
  }) {
    return items
        .map(
          (item) => format(
            item.amount,
            currencyCode: item.currencyCode,
            currencySymbol: item.currencySymbol,
          ),
        )
        .join(separator);
  }

  /// Форматування ціни абонемента за його параметрами.
  static String formatPackagePrice({
    required int price,
    required String currency,
    required String currencySymbol,
  }) {
    final sym = currencySymbol.trim().isNotEmpty
        ? currencySymbol.trim()
        : symbolForCode(currency);
    if (price == 0) {
      return '0 $sym';
    }
    return format(price, currencyCode: currency, currencySymbol: sym);
  }

  static String symbolForCode(String code) {
    switch (code.trim().toUpperCase()) {
      case 'EUR':
        return '€';
      case 'USD':
        return '\$';
      case 'GBP':
        return '£';
      case 'PLN':
        return 'zł';
      case 'CHF':
        return 'CHF';
      case 'CZK':
        return 'Kč';
      case 'UAH':
      default:
        return '₴';
    }
  }
}
