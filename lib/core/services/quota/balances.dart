import '../../models/provider_usage.dart';
import 'values.dart';

ProviderBalance parseDeepSeek(Map body) {
  final rows = body['balance_infos'];
  if (rows is! List || rows.isEmpty || rows.first is! Map) {
    throw const FormatException();
  }
  final row = rows.first as Map;
  final currency = row['currency'];
  if (currency is! String || currency.isEmpty) throw const FormatException();
  return ProviderBalance(
    amount(row['total_balance']),
    currency,
    paid: number(row['topped_up_balance']),
    bonus: number(row['granted_balance']),
  );
}

ProviderBalance parseMoonshot(Map data, String host) => ProviderBalance(
  amount(data['available_balance']),
  host.endsWith('.ai') ? 'USD' : 'CNY',
  paid: number(data['cash_balance']),
  bonus: number(data['voucher_balance']),
);

ProviderBalance parseOpenRouter(Map data) => ProviderBalance(
  amount(data['total_credits']) - amount(data['total_usage']),
  'USD',
);

ProviderBalance parseSiliconFlow(Map data, String host) => ProviderBalance(
  amount(data['totalBalance']),
  host.endsWith('.cn') ? 'CNY' : 'USD',
  paid: number(data['chargeBalance']),
  bonus: number(data['balance']),
);
