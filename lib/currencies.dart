import 'models.dart';

// Only three currencies, per Shawon (Dec 14): BDT, USD, JPY.
// BDT values match his imported data (symbol " Tk", so amounts render
// "- Tk4,830.00" exactly as the original).
const _rows = <List<Object>>[
 ['BDT','Bangladeshi Taka',' Tk',50,2,'Bangladeshi taka',true,false],
 ['USD','United States Dollar',r'$',840,2,'US dollars',true,false],
 ['JPY','Japanese Yen','¥',392,0,'Japanese yen',true,false],
];
const currencyFlags = <String, String>{
  'BDT': '🇧🇩', 'USD': '🇺🇸', 'JPY': '🇯🇵',
};
List<Currency> allCurrencies() => _rows.map((r) => Currency()
  ..code = r[0] as String ..name = r[1] as String ..symbol = r[2] as String
  ..number = r[3] as int ..decimalDigits = r[4] as int ..namePlural = r[5] as String
  ..symbolOnLeft = r[6] as bool ..spaceBetweenAmountAndSymbol = r[7] as bool
  ..thousandsSeparator = ',' ..decimalSeparator = '.' ..flag = null ..isFlagImage = false).toList();
