import '../../models/provider_quota_source.dart';
import '../../models/provider_usage.dart';
import 'values.dart';

extension RelayQuery on BalanceMode {
  String get relayPath => switch (this) {
    BalanceMode.sub2api => '/v1/usage',
    BalanceMode.newApi => '/api/usage/token',
    BalanceMode.openAiBilling => '/v1/dashboard/billing/subscription',
    _ => throw StateError('Not a relay'),
  };

  Future<ProviderBalance> readRelay(Future<Map> Function(String) get) async {
    final body = await get(relayPath);
    switch (this) {
      case BalanceMode.sub2api:
        if (body['isValid'] != true) throw const FormatException();
        final quota = body['quota'];
        if (quota is Map && quota['remaining'] != null) {
          return ProviderBalance(amount(quota['remaining']), 'USD');
        }
        if (body['balance'] != null) {
          return ProviderBalance(amount(body['balance']), 'USD');
        }
        final left = amount(body['remaining']);
        if (left < 0) throw const FormatException();
        return ProviderBalance(left, 'USD');
      case BalanceMode.newApi:
        final data = body['data'];
        if (data is! Map || data['unlimited_quota'] == true) {
          throw const FormatException();
        }
        // The relay defines the value of a point. Never assume a conversion.
        return ProviderBalance(amount(data['total_available']), null);
      case BalanceMode.openAiBilling:
        final limit = amount(body['hard_limit_usd']);
        if (limit >= 1e8) throw const FormatException();
        final usage = await get('/v1/dashboard/billing/usage');
        return ProviderBalance(
          limit - amount(usage['total_usage']) / 100,
          'USD',
        );
      default:
        throw StateError('Not a relay');
    }
  }
}
