import '../../scoring/domain/delivery_event.dart';

abstract interface class StatisticsRepository {
  Stream<Map<String, List<DeliveryEvent>>> watchAllDeliveriesByMatch();
}

class UnconfiguredStatisticsRepository implements StatisticsRepository {
  @override
  Stream<Map<String, List<DeliveryEvent>>> watchAllDeliveriesByMatch() =>
      Stream.value(const {});
}
