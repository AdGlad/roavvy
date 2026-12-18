import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/commerce/commerce_flag.dart';
import '../../core/providers.dart' show tripListProvider;
import '../../core/ux_v3_flags.dart';
import '../cards/journey_card.dart' show JourneyStyle;
import '../memory/memory_anniversary_photo.dart';
import '../merch/achievement_merch_option_screen.dart';
import '../merch/local_mockup_preview_screen.dart';
import '../merch/merch_country_selection_screen.dart';
import '../merch/merch_cart_screen.dart' show MerchCartScreen;
import '../merch/merch_orders_screen.dart';
import '../merch/merch_shop_screen.dart';
import '../merch/pulse_merch_option_screen.dart';
import '../studio_v2_commerce/studio_v2_entry.dart';
import '../studio_v2_commerce/signature_tees/my_tees_screen.dart';
import '../studio_v2_commerce/signature_tees/pair_tees_screen.dart';
import '../studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import '../studio_v2_commerce/signature_tees/signature_tee_widgets.dart';
import '../studio_v2_commerce/signature_tees/signature_tees.dart'
    show
        TeePair,
        journeyPairFor,
        signatureCatalogProvider,
        signaturePackSyncProvider;
import '../studio_v2_commerce/signature_tees/tee_reorder.dart';
import '../studio_v2_commerce/signature_tees/trip_tee_row.dart';
import '../studio_v2_commerce/signature_tees/wear_it.dart';
import '../studio_v2_commerce/signature_tees/wear_it_pending.dart';
import '../studio_v2_commerce/signature_tees/wear_it_sheet.dart';

export '../merch/merch_cart_screen.dart' show merchCartCountProvider;

/// The only way into commerce (t-shirt design, print, shop, cart, orders)
/// from outside `features/merch/` and `features/studio_v2*/`. ADR-180.
///
/// Every opener is a no-op when commerce is off, and every visible entry
/// point is wrapped in [CommerceGate] or checks [isAvailable] so it is
/// hidden, never disabled. `test/architecture/commerce_boundary_test.dart`
/// fails the build if a screen elsewhere imports a commerce screen directly.
abstract final class CommerceEntry {
  /// Whether commerce entry points should be shown. Rebuilds on change.
  static bool isAvailable(WidgetRef ref) => ref.watch(commerceEnabledProvider);

  /// Keeps the tee designs fresh from Storage (M243): call at app start and
  /// on resume. Starts the hourly check the first time commerce is on and,
  /// on [resumed], checks again when the last check is stale. A no-op when
  /// commerce is off.
  static void keepDesignsFresh(WidgetRef ref, {bool resumed = false}) {
    if (!ref.read(commerceEnabledProvider)) return;
    final sync = ref.read(signaturePackSyncProvider.notifier);
    sync.start();
    if (resumed) sync.onResume();
  }

  /// Whether the legacy tee/merch entry points should be shown (M216):
  /// commerce on AND `ROAVVY_LEGACY_MERCH`. Rebuilds on change.
  static bool isLegacyAvailable(WidgetRef ref) =>
      ref.watch(legacyMerchEnabledProvider);

  static bool _on(BuildContext context) => ProviderScope.containerOf(
    context,
    listen: false,
  ).read(commerceEnabledProvider);

  static bool _legacyOn(BuildContext context) => ProviderScope.containerOf(
    context,
    listen: false,
  ).read(legacyMerchEnabledProvider);

  static Future<void> _push(BuildContext context, WidgetBuilder builder) {
    if (!_on(context)) return Future<void>.value();
    return Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: builder));
  }

  /// [_push] for a legacy flow (M216): a no-op unless legacy merch is on.
  static Future<void> _pushLegacy(BuildContext context, WidgetBuilder builder) {
    if (!_legacyOn(context)) return Future<void>.value();
    return _push(context, builder);
  }

  /// Merch options for an unlocked achievement.
  static Future<void> openAchievementMerch(
    BuildContext context,
    Achievement achievement,
  ) => _pushLegacy(
    context,
    (_) => AchievementMerchOptionScreen(achievement: achievement),
  );

  /// Merch options for a memory-anniversary photo.
  static Future<void> openPulseMerch(
    BuildContext context, {
    required MemoryAnniversaryPhoto hero,
    required List<TripRecord> allTrips,
    required List<EffectiveVisitedCountry> allVisits,
  }) => _pushLegacy(
    context,
    (_) => PulseMerchOptionScreen(
      hero: hero,
      allTrips: allTrips,
      allVisits: allVisits,
    ),
  );

  /// Country picker that leads into the product browser.
  static Future<void> openCountryMerch(
    BuildContext context, {
    List<String>? preSelectedCodes,
  }) => _pushLegacy(
    context,
    (_) => MerchCountrySelectionScreen(preSelectedCodes: preSelectedCodes),
  );

  /// Print a confirmed travel card on a garment.
  static Future<void> openCardPrint(BuildContext context, CardPrintRequest r) =>
      _pushLegacy(
        context,
        (_) => LocalMockupPreviewScreen(
          selectedCodes: r.selectedCodes,
          allCodes: r.allCodes,
          trips: r.trips,
          artworkImageBytes: r.artworkImageBytes,
          artworkConfirmationId: r.artworkConfirmationId,
          initialTemplate: r.initialTemplate,
          initialJourneyStyle: r.initialJourneyStyle,
          confirmedAspectRatio: r.confirmedAspectRatio,
          confirmedEntryOnly: r.confirmedEntryOnly,
          cardId: r.cardId,
          titleOverride: r.titleOverride,
          subtitleOverride: r.subtitleOverride,
          stampColor: r.stampColor,
          dateColor: r.dateColor,
          transparentBackground: r.transparentBackground,
          stampSizeMultiplier: r.stampSizeMultiplier,
          stampJitterFactor: r.stampJitterFactor,
          stampLayoutSeed: r.stampLayoutSeed,
        ),
      );

  /// The user's merch orders.
  static Future<void> openOrders(BuildContext context) =>
      _push(context, (_) => const MerchOrdersScreen());

  /// The cart: where Signature tees wait for checkout. "Continue shopping"
  /// goes to the tees (M278).
  static Future<void> openCart(BuildContext context) => _push(
    context,
    (_) => const MerchCartScreen(onContinueShopping: _continueShopping),
  );

  /// From the cart to "My tees", in the cart's place (M278).
  static void _continueShopping(BuildContext context) {
    if (!_on(context)) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder:
            (_) => const MyTeesScreen(
              onOpenTee: openSignatureTee,
              onOpenPairs: openPairTees,
              onOpenCart: openCart,
            ),
      ),
    );
  }

  /// The signature tee product page for [countryCode] (M200), opened on
  /// design [packId] (null: the country's default design).
  static Future<void> openSignatureTee(
    BuildContext context,
    String countryCode, {
    String? packId,
  }) => _push(
    context,
    (_) => SignatureTeeScreen(
      countryCode: countryCode.toUpperCase(),
      packId: packId,
      onOpenCart: openCart,
    ),
  );

  /// "My tees": signature tees for every visited country (M200), with the
  /// "Two countries" row on top when a two-country design exists (M213).
  static Future<void> openMyTees(BuildContext context) => _push(
    context,
    (_) => const MyTeesScreen(
      onOpenTee: openSignatureTee,
      onOpenPairs: openPairTees,
      onOpenCart: openCart,
    ),
  );

  /// The tee page for two or more countries (M213; any count M241):
  /// [pair].a prints on the left. Opened on design [packId] (null: the
  /// group's first design).
  static Future<void> openPairTee(
    BuildContext context,
    TeePair pair, {
    String? packId,
  }) => _push(
    context,
    (_) => SignatureTeeScreen(
      countryCode: pair.a,
      groupWith: pair.rest,
      packId: packId,
      onOpenCart: openCart,
    ),
  );

  /// "Buy again" from My orders (M235): the tee page for [order]'s country or
  /// pair, opened on the design, layout, Roavvy mark, shirt and size it was
  /// bought with. Everything can be changed, and it is bought through the
  /// normal add-to-cart flow. The one place Buy again goes, so a future tee
  /// flow (M217) can repoint it.
  static Future<void> openTeeReorder(BuildContext context, TeeReorder order) {
    debugPrint(
      '[MERCH] BuyAgainOpened pack=${order.packId} '
      'countries=${order.countries.join('+')} complete=${order.complete}',
    );
    return _push(
      context,
      (_) => SignatureTeeScreen(
        countryCode: order.countryCode,
        groupWith: order.groupWith,
        packId: order.packId,
        reorder: order,
        onOpenCart: openCart,
      ),
    );
  }

  /// "Countries together": suggested groups and pick two or more (M213,
  /// M241).
  static Future<void> openPairTees(BuildContext context) => _push(
    context,
    (_) => PairTeesScreen(onOpenPair: (c, p) => openPairTee(c, p)),
  );

  /// The trip sheet's two-country tee: [trip]'s country with its neighbour
  /// on the same journey. Hidden when commerce is off, when the journey has
  /// one country, or when there is no two-country design. [onOpen] replaces
  /// the default tap (e.g. to close a sheet first).
  static Widget tripPairTeeCard(TripRecord trip, {OpenPairTee? onOpen}) =>
      CommerceGate(
        child: Consumer(
          builder: (context, ref, _) {
            final trips = ref.watch(tripListProvider).valueOrNull ?? const [];
            return TripPairTeeCard(
              pair: journeyPairFor(trips, trip),
              onOpen: onOpen ?? (c, p) => openPairTee(c, p),
            );
          },
        ),
      );

  /// The trip memory sheet's single compact tee row (M333): the journey's
  /// two-country tee when there is one, else [trip]'s country tee. Hidden
  /// when commerce is off or neither has a design. [beforeOpen] runs first
  /// (e.g. to close the sheet) and returns the context to open from.
  static Widget tripTeeRow(
    TripRecord trip, {
    BuildContext Function(BuildContext context)? beforeOpen,
  }) => CommerceGate(
    child: Consumer(
      builder: (context, ref, _) {
        final trips = ref.watch(tripListProvider).valueOrNull ?? const [];
        final cc = trip.countryCode.toUpperCase();
        final analytics = ref.read(wearItAnalyticsProvider);
        return TripTeeRow(
          countryCode: cc,
          pair: journeyPairFor(trips, trip),
          // M367: the conversion guard rail.
          onShown: () => analytics.shown(WearItSource.tripSheet),
          onOpenCountry: (c) {
            analytics.tapped(WearItSource.tripSheet, kind: 'single');
            openSignatureTee(beforeOpen?.call(c) ?? c, cc);
          },
          onOpenPair: (c, p) {
            analytics.tapped(WearItSource.tripSheet, kind: 'pair');
            openPairTee(beforeOpen?.call(c) ?? c, p);
          },
        );
      },
    ),
  );

  /// The "Your (country) tees" card for a visited country (country page,
  /// trip sheet): every signature design, in a row. Hidden when commerce is
  /// off or there is no tee for the country. [onOpen] replaces the default
  /// tap (e.g. to close a sheet first); it should still open the tee through
  /// [openSignatureTee].
  static Widget signatureTeeCard(String countryCode, {OpenTee? onOpen}) =>
      CommerceGate(
        child: SignatureTeeCard(
          countryCode: countryCode,
          onOpen:
              onOpen ?? (c, id) => openSignatureTee(c, countryCode, packId: id),
        ),
      );

  // ── "Wear it" after a new-country celebration (M222) ──────────────────────

  /// After a scan's celebration: offers the new countries' tee in the
  /// "Wear it" sheet when every guard rail allows (commerce on, "Tee
  /// suggestions" on, not the first import, not muted by "Not now", and a
  /// design fits). Completes once the sheet, and any tee page it opened, is
  /// closed, so the caller can carry on with its flow.
  ///
  /// The scan flow calls this once per scan: that is the one-sheet-per-scan
  /// rule.
  static Future<void> maybeShowWearIt(
    BuildContext context,
    List<String> newCodes, {
    required bool isFirstImport,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final commerceOn = container.read(commerceEnabledProvider);
    if (!commerceOn) return;
    // M367 (`ux_v3_structure`): memories first, merch last. No sheet at the
    // moment of discovery; the next app open offers it instead
    // ([maybeShowPendingWearIt]).
    if (container.read(uxV3FlagsProvider).structure) {
      if (newCodes.isEmpty) return;
      try {
        await container
            .read(wearItPendingStoreProvider)
            .record(
              newCodes,
              isFirstImport: isFirstImport,
              now: container.read(wearItClockProvider)(),
            );
      } catch (_) {
        // A tee offer never gets in the way of the scan flow.
      }
      return;
    }
    final WearItDecision decision;
    try {
      final store = container.read(wearItStoreProvider);
      // The packs load once per session; the offer needs them.
      await container.read(signatureCatalogProvider.future);
      decision = decideWearIt(
        commerceOn: commerceOn,
        suggestionsOn: await container.read(teeSuggestionsProvider.future),
        isFirstImport: isFirstImport,
        mutedUntil: await store.mutedUntil(),
        now: container.read(wearItClockProvider)(),
        offer: container.read(wearItOfferProvider(wearItKey(newCodes))),
      );
    } catch (_) {
      // A tee offer never gets in the way of the scan flow.
      return;
    }
    if (decision != WearItDecision.show || !context.mounted) return;
    await _runWearIt(
      context,
      container.read(wearItOfferProvider(wearItKey(newCodes)))!,
      source: WearItSource.celebration,
    );
  }

  /// M367 (`ux_v3_structure`): the "Wear it" offer a scan left for the next
  /// app open. [coldStart] is a fresh launch; otherwise [backgroundedAt] is
  /// when the app went away (see [isWearItNextOpen]). Shows at most once:
  /// the pending offer is cleared as soon as it is considered, whether the
  /// guard rails (commerce on, Tee suggestions on, not the first import, not
  /// muted, a design fits) let it show or not. Returns whether it showed.
  static Future<bool> maybeShowPendingWearIt(
    BuildContext context, {
    required bool coldStart,
    DateTime? backgroundedAt,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    if (!container.read(uxV3FlagsProvider).structure) return false;
    final commerceOn = container.read(commerceEnabledProvider);
    if (!commerceOn) return false;
    final WearItOffer? offer;
    try {
      final pendingStore = container.read(wearItPendingStoreProvider);
      final pending = await pendingStore.read();
      if (pending == null) return false;
      final now = container.read(wearItClockProvider)();
      if (!isWearItNextOpen(
        pending: pending,
        coldStart: coldStart,
        backgroundedAt: backgroundedAt,
        now: now,
      )) {
        return false;
      }
      await pendingStore.clear();
      await container.read(signatureCatalogProvider.future);
      final candidate = container.read(
        wearItOfferProvider(wearItKey(pending.codes)),
      );
      final decision = decideWearIt(
        commerceOn: commerceOn,
        suggestionsOn: await container.read(teeSuggestionsProvider.future),
        isFirstImport: pending.isFirstImport,
        mutedUntil: await container.read(wearItStoreProvider).mutedUntil(),
        now: now,
        offer: candidate,
      );
      offer = decision == WearItDecision.show ? candidate : null;
    } catch (_) {
      return false;
    }
    if (offer == null || !context.mounted) return false;
    await _runWearIt(context, offer, source: WearItSource.nextOpen);
    return true;
  }

  /// The sheet for [codes] with the guard rails off: the scan result's
  /// "Make my travel shirt" and Settings → About. Needs commerce on; with no
  /// design for [codes] it says so (M305).
  static Future<void> previewWearIt(
    BuildContext context,
    List<String> codes,
  ) async {
    if (!_on(context)) return;
    final container = ProviderScope.containerOf(context, listen: false);
    await container.read(signatureCatalogProvider.future);
    final offer = container.read(wearItOfferProvider(wearItKey(codes)));
    if (!context.mounted) return;
    if (offer == null) {
      // M305: say so instead of doing nothing.
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          key: Key('wear-it-no-designs'),
          content: Text('Tees for your countries are coming soon.'),
        ),
      );
      return;
    }
    await _runWearIt(context, offer, mute: false, source: WearItSource.preview);
  }

  static Future<void> _runWearIt(
    BuildContext context,
    WearItOffer offer, {
    bool mute = true,
    required String source,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final log = container.read(wearItLoggerProvider);
    final analytics = container.read(wearItAnalyticsProvider);
    log(kWearItShown, wearItParams(offer));
    unawaited(analytics.shown(source, kind: wearItKind(offer)));
    final result = await showWearItSheet(context, offer);
    final open = result.open;
    if (open != null) {
      log(kWearItOpened, wearItParams(open));
      unawaited(analytics.tapped(source, kind: wearItKind(open)));
      if (context.mounted) await openWearIt(context, open);
      return;
    }
    log(kWearItDismissed, {
      ...wearItParams(offer),
      'via': result.notNow ? 'not_now' : 'swipe',
    });
    if (result.notNow && mute) {
      await container
          .read(wearItStoreProvider)
          .muteFrom(container.read(wearItClockProvider)());
    }
  }

  /// Where "Make my tee" goes. One place, so TeeFlow (M217) can repoint it:
  /// a single country opens its tee page, a pair opens the pair's tee page,
  /// and several open the first (the sheet resolves a pick to a single).
  static Future<void> openWearIt(
    BuildContext context,
    WearItOffer offer,
  ) => switch (offer) {
    WearItSingle(:final countryCode) => openSignatureTee(context, countryCode),
    WearItPair(:final pair) => openPairTee(context, pair),
    WearItMany(:final countryCodes) => openSignatureTee(
      context,
      countryCodes.first,
    ),
  };

  /// Settings: the "Tee suggestions" switch for the "Wear it" sheet.
  /// Hidden when commerce is off.
  static Widget teeSuggestionsSwitch() => CommerceGate(
    child: Consumer(
      builder:
          (context, ref, _) => SwitchListTile(
            key: const Key('tee-suggestions-switch'),
            title: const Text('Tee suggestions'),
            subtitle: const Text('Offer a tee when you find a new country'),
            value: ref.watch(teeSuggestionsProvider).valueOrNull ?? true,
            onChanged: (v) => ref.read(teeSuggestionsProvider.notifier).set(v),
          ),
    ),
  );

  /// The Stats card that opens "My tees".
  static Widget myTeesCard() =>
      const CommerceGate(child: MyTeesCard(onOpen: openMyTees));

  /// The T-Shirt Studio V2 app, for the dev `STUDIO_V2` boot path.
  static Widget studio() => const StudioV2Entry();

  /// The Shop tab body. The shell only builds it when commerce is on.
  ///
  /// M216: the V1 shop hub only under `ROAVVY_LEGACY_MERCH`. Otherwise the
  /// tab is "Tees": My tees (every visited country's Signature designs, the
  /// two-country row on top) with the cart in the app bar. M224 replaces it.
  static Widget shopTab() => Consumer(
    builder:
        (context, ref, _) =>
            ref.watch(legacyMerchEnabledProvider)
                ? const MerchShopScreen()
                : MyTeesScreen(
                  title: 'Tees',
                  onOpenTee: openSignatureTee,
                  onOpenPairs: openPairTees,
                  onOpenCart: openCart,
                ),
  );
}

/// Everything a travel card hands to the garment preview when printed.
class CardPrintRequest {
  const CardPrintRequest({
    required this.selectedCodes,
    required this.allCodes,
    required this.trips,
    required this.artworkImageBytes,
    required this.artworkConfirmationId,
    required this.initialTemplate,
    required this.initialJourneyStyle,
    required this.confirmedAspectRatio,
    required this.confirmedEntryOnly,
    this.cardId,
    this.titleOverride,
    this.subtitleOverride,
    this.stampColor,
    this.dateColor,
    this.transparentBackground = false,
    this.stampSizeMultiplier = 1.0,
    this.stampJitterFactor = 0.4,
    this.stampLayoutSeed,
  });

  final List<String> selectedCodes;
  final List<String> allCodes;
  final List<TripRecord> trips;
  final Uint8List artworkImageBytes;
  final String? artworkConfirmationId;
  final CardTemplateType initialTemplate;
  final JourneyStyle initialJourneyStyle;
  final double confirmedAspectRatio;
  final bool confirmedEntryOnly;
  final String? cardId;
  final String? titleOverride;
  final String? subtitleOverride;
  final Color? stampColor;
  final Color? dateColor;
  final bool transparentBackground;
  final double stampSizeMultiplier;
  final double stampJitterFactor;
  final int? stampLayoutSeed;
}

/// [CommerceGate] for a legacy tee/merch entry point (M216): shown only when
/// commerce is on AND `ROAVVY_LEGACY_MERCH` is set; otherwise nothing.
class LegacyMerchGate extends ConsumerWidget {
  const LegacyMerchGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      CommerceEntry.isLegacyAvailable(ref) ? child : const SizedBox.shrink();
}

/// Builds [child] only when commerce is on; otherwise nothing at all.
/// Hide, never disable (ADR-180).
class CommerceGate extends ConsumerWidget {
  const CommerceGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      CommerceEntry.isAvailable(ref) ? child : const SizedBox.shrink();
}
