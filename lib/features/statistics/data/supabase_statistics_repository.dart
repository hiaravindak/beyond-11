import 'package:supabase_flutter/supabase_flutter.dart';

import '../../scoring/domain/delivery_event.dart';
import 'statistics_repository.dart';

class SupabaseStatisticsRepository implements StatisticsRepository {
  SupabaseStatisticsRepository({required this.client});

  final SupabaseClient client;

  @override
  Stream<Map<String, List<DeliveryEvent>>> watchAllDeliveriesByMatch() {
    return client
        .from('deliveries')
        .stream(primaryKey: ['id'])
        .order('sequence_number', ascending: true)
        .map((rows) {
          final grouped = <String, List<DeliveryEvent>>{};
          for (final row in rows) {
            final event = DeliveryEvent.fromSupabase(row);
            grouped.putIfAbsent(event.matchId, () => []).add(event);
          }
          return grouped;
        });
  }
}
