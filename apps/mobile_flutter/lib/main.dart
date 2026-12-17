import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:country_lookup/country_lookup.dart';
import 'package:region_lookup/region_lookup.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tz;

import 'app.dart';
import 'core/analytics/app_analytics.dart';
import 'core/commerce/commerce_flag.dart';
import 'features/commerce_entry/commerce_entry.dart';
import 'core/notification_service.dart';
import 'core/remote_config_service.dart';
import 'core/providers.dart';
import 'features/heritage/world_heritage_lookup_service.dart';
import 'data/db/roavvy_database.dart';

import 'core/env/app_env.dart';

/// Startup breadcrumb visible in the Xcode console / Console.app in ALL build
/// modes (uses print, not debugPrint, so release builds emit it too). Used to
/// diagnose device-specific launch stalls: the last emitted stage is the one
/// that hung.
void _stage(String name) {
  // ignore: avoid_print
  print('[roavvy-startup] $name');
}

/// Developer-only flag to boot the parallel T-Shirt Studio **V2** shell instead
/// of the production app. Default `false` → production behaviour is unchanged.
/// Enable with `flutter run --dart-define=STUDIO_V2=true --dart-define=ROAVVY_COMMERCE=true`
/// (or use the dedicated
/// entrypoint `lib/main_studio_v2.dart`). Never affects the V1 flow.
const bool kStudioV2Enabled = bool.fromEnvironment('STUDIO_V2');

Future<void> main() async {
  // A release build is the App Store build: never the dev Studio shell
  // (M189). `assert` is stripped from release, so this is a real check.
  if (kReleaseMode && kStudioV2Enabled) {
    throw StateError('STUDIO_V2 must not be set in a release build.');
  }
  // Studio is commerce: a build without ROAVVY_COMMERCE never boots it, and
  // the whole branch is tree-shaken out (ADR-180).
  if (kStudioV2Enabled && kCommerceBuild) {
    WidgetsFlutterBinding.ensureInitialized();
    // The Studio asks who is signed in so saved designs belong to an account,
    // and reads the live store price. Both go through Firebase, and an
    // uninitialised FirebaseAuth throws out of build() — a black screen on
    // launch. Failure here is survivable (no account → designs stay with the
    // device), so it must not take the dev build down with it either.
    try {
      await Firebase.initializeApp(options: AppEnv.current.firebaseOptions);
    } catch (e) {
      _stage('STUDIO_V2: Firebase unavailable ($e) — device-scoped');
    }
    // Wire the real on-device travel database so V2 reads the user's actual
    // trips (tripListProvider). Without this override roavvyDatabaseProvider
    // throws, tripListProvider errors, and StudioV2App hangs on a blank spinner.
    final db = RoavvyDatabase(driftDatabase(name: 'roavvy'));
    // The Travels step hosts the real globe, which reads the bundled map data.
    // Without these V2 boots fine and then throws the moment anyone reaches
    // Travels.
    final (countryGeo, regionGeo) =
        await (
          rootBundle.load('assets/geodata/ne_countries.bin'),
          rootBundle.load('assets/geodata/ne_admin1.bin'),
        ).wait;
    // The globe asks the lookup engines for polygons; they assert if the map
    // data has not been handed to them first.
    initCountryLookup(countryGeo.buffer.asUint8List());
    initRegionLookup(regionGeo.buffer.asUint8List());
    // ProviderScope so V2 can read real Roavvy travel data; the cart adapter
    // gives this dev entrypoint a working Review → cart hand-off.
    runApp(
      ProviderScope(
        overrides: [
          roavvyDatabaseProvider.overrideWithValue(db),
          geodataBytesProvider.overrideWithValue(
            countryGeo.buffer.asUint8List(),
          ),
          regionGeodataBytesProvider.overrideWithValue(
            regionGeo.buffer.asUint8List(),
          ),
        ],
        child: CommerceEntry.studio(),
      ),
    );
    return;
  }
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      _stage('binding-initialized');
      tz.initializeTimeZones();

      try {
        // Start bundled-asset loads immediately (native only) so the disk I/O
        // overlaps with Firebase/plugin initialisation below.
        final assetsFuture =
            kIsWeb
                ? null
                : (
                  rootBundle.load('assets/geodata/ne_countries.bin'),
                  rootBundle.load('assets/geodata/ne_admin1.bin'),
                  rootBundle.loadString('assets/geodata/whs_sites.json'),
                ).wait;

        // Notification plugin init is local and independent of Firebase —
        // run both concurrently.
        _stage('env: ${AppEnv.current.name} (${AppEnv.current.projectId})');
        await (
          NotificationService.instance.init(),
          Firebase.initializeApp(options: AppEnv.current.firebaseOptions),
        ).wait;
        _stage('firebase-and-notifications-ready');

        await FirebaseAppCheck.instance.activate(
          appleProvider:
              kDebugMode
                  ? AppleProvider.debug
                  : AppleProvider.appAttestWithDeviceCheckFallback,
          androidProvider:
              kDebugMode
                  ? AndroidProvider.debug
                  : AndroidProvider.playIntegrity,
        );
        _stage('appcheck-activated');

        // Route Flutter framework errors to Crashlytics.
        FlutterError.onError =
            FirebaseCrashlytics.instance.recordFlutterFatalError;

        if (kDebugMode) {
          // Dev builds: disable crash collection and drop any report backlog.
          // Crashlytics "urgent mode" (previous run crashed) uploads reports
          // synchronously on the main thread at launch; on a slow network that
          // blocks every platform-channel call and freezes startup. Release
          // builds are unaffected.
          unawaited(
            FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(false),
          );
          unawaited(FirebaseCrashlytics.instance.deleteUnsentReports());
        }

        // Local-only (settings + defaults). The network fetch runs in the
        // background inside initialise() and can never block startup.
        await RemoteConfigService.initialise();
        _stage('remote-config-initialised');

        // M325: analytics stay off until the user consents (ADR-197).
        unawaited(AppAnalytics.instance.applyStoredConsent());

        // On web we only serve the public landing page — SQLite is not available
        // without a WASM worker, and the landing page needs neither the DB nor
        // the geodata binary assets.  Run a minimal ProviderScope so GoRouter
        // can render the landing page without touching any native-only code.
        if (kIsWeb) {
          runApp(const ProviderScope(child: RoavvyApp()));
          return;
        }

        // ── Native (iOS / Android) path ──────────────────────────────────────

        // Configure iOS audio session before any AudioPlayer is used.
        // playback + mixWithOthers: sounds play even when the ringer switch is
        // off, and layer over background music without interrupting it.
        // Must match AppDelegate.configureAudioSession() (M111).
        await AudioPlayer.global.setAudioContext(
          AudioContext(
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
              options: {AVAudioSessionOptions.mixWithOthers},
            ),
          ),
        );
        _stage('audio-context-set');

        FirebaseFirestore.instance.settings = const Settings(
          persistenceEnabled: true,
          cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
        );

        // Asset loads were started before Firebase init; by now they have
        // typically already completed.
        final (countryData, regionData, whsJson) = await assetsFuture!;
        _stage('assets-loaded');

        final countryBytes = countryData.buffer.asUint8List(
          countryData.offsetInBytes,
          countryData.lengthInBytes,
        );
        final regionBytes = regionData.buffer.asUint8List(
          regionData.offsetInBytes,
          regionData.lengthInBytes,
        );
        initCountryLookup(countryBytes);
        initRegionLookup(regionBytes);

        // M119: load World Heritage Site dataset (ADR-164).
        WorldHeritageLookupService.init(whsJson);

        final db = RoavvyDatabase(driftDatabase(name: 'roavvy'));
        _stage('database-opened-calling-runApp');

        runApp(
          ProviderScope(
            overrides: [
              geodataBytesProvider.overrideWithValue(countryBytes),
              regionGeodataBytesProvider.overrideWithValue(regionBytes),
              roavvyDatabaseProvider.overrideWithValue(db),
            ],
            child: const RoavvyApp(),
          ),
        );
      } catch (e, stack) {
        _stage('INIT-ERROR: $e');
        debugPrint('Initialization error: $e\n$stack');
        runApp(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.red,
                        size: 48,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Failed to start Roavvy',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(e.toString(), textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed:
                            () => WidgetsBinding.instance.handleBeginFrame(
                              Duration.zero,
                            ),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
    },
    (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    },
  );
}
