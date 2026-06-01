import 'package:shared_preferences/shared_preferences.dart';

class GuestUsageService {
  static const int freeLimit = 3;
  static const String _guestUseCountKey = 'guest_calculation_count';

  Future<int> getGuestUseCount() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_guestUseCountKey) ?? 0;
  }

  Future<int> remainingGuestUses() async {
    final used = await getGuestUseCount();
    final remaining = freeLimit - used;
    return remaining < 0 ? 0 : remaining;
  }

  Future<bool> canUseAsGuest() async {
    final used = await getGuestUseCount();
    return used < freeLimit;
  }

  Future<int> recordGuestCalculation() async {
    final prefs = await SharedPreferences.getInstance();
    final next = (prefs.getInt(_guestUseCountKey) ?? 0) + 1;
    await prefs.setInt(_guestUseCountKey, next);
    return next;
  }

  Future<void> resetGuestCounterForTesting() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_guestUseCountKey);
  }
}
