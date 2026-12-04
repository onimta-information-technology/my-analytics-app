import 'package:ballys_reservation_app/data/repositories/member_profile_repository.dart';
import 'package:ballys_reservation_app/data/services/api_service.dart';
import 'package:ballys_reservation_app/models/member/trip_history.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ballys_reservation_app/utils/secure_storage.dart';

class TripHistoryNotifier extends StateNotifier<List<TripHistory>> {
  final MemberProfileRepository memberProfileRepository;

  TripHistoryNotifier(this.memberProfileRepository)
    : super([
    
      ]);

  Future<void> getTripHistory({
    required String playerId,
    required String dateFrom,
    required String dateTo,
  }) async {
    try {
      final tripHistory = await memberProfileRepository.getTripHistory(
        dateFrom: dateFrom,
        dateTo: dateTo,
        playerId: playerId,
      );
      state = tripHistory;
    } catch (e, st) {
      print('TripHistoryNotifier: failed to load trip history: $e\n$st');
      state = [];
    }
  }
  Future<void> getTripHistory2({
    required String playerId,
    required String dateFrom,
    required String dateTo,
  }) async {
    try {
      final tripHistory = await memberProfileRepository.getTripHistory2(
        dateFrom: dateFrom,
        dateTo: dateTo,
        playerId: playerId,
      );
      state = tripHistory;
    } catch (e, st) {
      print('TripHistoryNotifier: failed to load trip history: $e\n$st');
      state = [];
    }
  }
  void reset() {
    state = [
     
    ];
  }
}

final flutterSecureStorageProvider = Provider(
  (ref) => SecureStorage.instance,
);

final apiServiceProvider = Provider((ref) {
  final storage = ref.read(flutterSecureStorageProvider);
  return ApiService(storage);
});

final memberProfileRepositoryProvider = Provider((ref) {
  final apiService = ref.read(apiServiceProvider);
  return MemberProfileRepository(apiService);
});

final tripHistoryProvider =
    StateNotifierProvider<TripHistoryNotifier, List<TripHistory>>((ref) {
      final memberProfileRepository = ref.read(memberProfileRepositoryProvider);
      return TripHistoryNotifier(memberProfileRepository);
    });
