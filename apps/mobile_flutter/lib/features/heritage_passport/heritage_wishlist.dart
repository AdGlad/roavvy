import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Heritage wishlist (M375, ADR-200 §5, `heritage_v2`): World Heritage sites
// the user has not been to and wants to visit. Local only: Heritage Daily
// data is private per-device state (ADR-002) and no synced store fits, so the
// wishlist lives next to it on the device.

/// Local store of wishlisted site ids.
class HeritageWishlistStore {
  HeritageWishlistStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kKey = 'heritage_wishlist_v1';

  Future<Set<String>> load() async => {
    ...?(await _prefs()).getStringList(kKey),
  };

  Future<void> save(Set<String> ids) async =>
      (await _prefs()).setStringList(kKey, ids.toList()..sort());
}

final heritageWishlistStoreProvider = Provider<HeritageWishlistStore>(
  (_) => HeritageWishlistStore(),
);

/// The wishlist: wishlisted site ids.
class HeritageWishlistNotifier extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    try {
      return await ref.watch(heritageWishlistStoreProvider).load();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> add(String siteId) => _write((s) => s..add(siteId));

  Future<void> remove(String siteId) => _write((s) => s..remove(siteId));

  Future<void> toggle(String siteId) => _write(
    (s) => s.contains(siteId) ? (s..remove(siteId)) : (s..add(siteId)),
  );

  Future<void> _write(Set<String> Function(Set<String>) change) async {
    final current = state.valueOrNull ?? await future;
    final next = change({...current});
    state = AsyncData(next);
    try {
      await ref.read(heritageWishlistStoreProvider).save(next);
    } catch (_) {
      // Storage unavailable: the change lasts for this session.
    }
  }
}

final heritageWishlistProvider =
    AsyncNotifierProvider<HeritageWishlistNotifier, Set<String>>(
      HeritageWishlistNotifier.new,
    );
