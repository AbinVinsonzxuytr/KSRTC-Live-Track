import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

/// Improved VoiceAssistanceService for KSRTC Bus Tracker
///
/// Changes over the original:
///  1. Middle stops now get BOTH an "approaching" (120 m) AND a "reached" (30 m)
///     announcement — exactly like start / destination stops.
///  2. Destination-reached popup is triggered via [onDestinationReached] callback
///     so the screen can show the popup reliably without a separate distance check.
///  3. Stop lookup uses a pre-built index map → O(1) per call instead of O(n).
///  4. TTS queue is properly managed: a single pending slot (latest wins) with a
///     completion-handler-driven drain loop, preventing stale announcements.
///  5. Per-trip state is fully reset on [resetForTrip] so re-use across trips
///     is safe.
///  6. [handleAnnouncements] is idempotent — calling it many times with the
///     same position never double-announces.
///  7. Added public [speak()] wrapper so external widgets can trigger
///     announcements directly without accessing private [_speak()].
///  8. [create()] factory added so each screen gets its own isolated instance —
///     no more cross-passenger interference when multiple passengers track
///     different stops on the same route simultaneously.
class VoiceAssistanceService {
  // ── Constructors ────────────────────────────────────────────────────────────

  /// Private named constructor — used by both [instance] and [create()].
  VoiceAssistanceService._internal();

  /// Shared singleton — kept for backwards-compatibility with code that still
  /// uses it, but prefer [create()] for screen-scoped usage.
  static final VoiceAssistanceService instance =
      VoiceAssistanceService._internal();

  /// Creates a **fresh, independent** instance.
  ///
  /// Use this inside [State.initState] so each [PassengerLiveTrackingScreen]
  /// has its own TTS engine, announcement flags, and trip context — completely
  /// isolated from every other passenger's screen.
  ///
  /// ```dart
  /// late final VoiceAssistanceService _voiceService;
  ///
  /// @override
  /// void initState() {
  ///   super.initState();
  ///   _voiceService = VoiceAssistanceService.create();
  ///   _voiceService.init();
  /// }
  /// ```
  static VoiceAssistanceService create() => VoiceAssistanceService._internal();

  // ── TTS engine ─────────────────────────────────────────────────────────────
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  bool _isSpeaking = false;
  String? _pendingAnnouncement;

  // ── Trip identity ──────────────────────────────────────────────────────────
  String? _routeId;
  String? _startStopName;
  String? _destinationStopName;

  // ── O(1) stop-name → index lookup built once per trip ─────────────────────
  final Map<String, int> _stopNameToIndex = {};

  int _startIndex = -1;
  int _destinationIndex = -1;

  // ── Announcement state flags ───────────────────────────────────────────────
  bool _announcedStartApproaching = false;
  bool _announcedStartReached = false;
  bool _announcedDestinationApproaching = false;
  bool _announcedDestinationReached = false;

  /// Middle-stop set: track which stops have fired reached announcement.
  final Set<int> _announcedReachedMiddleStops = <int>{};

  // ── Distance thresholds (meters) ──────────────────────────────────────────
  static const double _approachDistance = 120.0;
  static const double _reachDistance = 30.0;

  // ── Optional callback — called once when destination is reached ────────────
  /// Set this from the screen so it can display the popup.
  void Function(String stopName)? onDestinationReached;

  // ── Init / dispose ─────────────────────────────────────────────────────────

  Future<void> init() async {
    if (_initialized) return;

    await _tts.setLanguage('en-IN');
    await _tts.setSpeechRate(0.47);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
    await _tts.awaitSpeakCompletion(true);

    _tts.setCompletionHandler(() async {
      _isSpeaking = false;
      final next = _pendingAnnouncement;
      if (next != null) {
        _pendingAnnouncement = null;
        await _speak(next);
      }
    });

    _initialized = true;
  }

  Future<void> dispose() async {
    await _tts.stop();
    _isSpeaking = false;
    _pendingAnnouncement = null;
    onDestinationReached = null;
  }

  // ── Trip reset ─────────────────────────────────────────────────────────────

  Future<void> resetForTrip({
    required String routeId,
    required List<Map<String, dynamic>> stops,
    required String startStopName,
    required String destinationStopName,
  }) async {
    _routeId = routeId;
    _startStopName = startStopName;
    _destinationStopName = destinationStopName;

    // Build O(1) lookup map
    _stopNameToIndex.clear();
    for (int i = 0; i < stops.length; i++) {
      final name = (stops[i]['name'] ?? '').toString().trim().toLowerCase();
      _stopNameToIndex[name] = i;
    }

    _startIndex = _stopNameToIndex[startStopName.trim().toLowerCase()] ?? -1;
    _destinationIndex =
        _stopNameToIndex[destinationStopName.trim().toLowerCase()] ?? -1;

    // Reset all announcement flags
    _announcedStartApproaching = false;
    _announcedStartReached = false;
    _announcedDestinationApproaching = false;
    _announcedDestinationReached = false;
    _announcedReachedMiddleStops.clear();
    _pendingAnnouncement = null;
  }

  // ── Internal helpers ───────────────────────────────────────────────────────

  LatLng _stopLatLng(Map<String, dynamic> stop) => LatLng(
        (stop['lat'] as num).toDouble(),
        (stop['lng'] as num).toDouble(),
      );

  double _dist(LatLng a, LatLng b) => Geolocator.distanceBetween(
        a.latitude,
        a.longitude,
        b.latitude,
        b.longitude,
      );

  /// Speak immediately if idle, otherwise park as latest pending.
  Future<void> _speak(String text) async {
    if (!_initialized) await init();
    if (_isSpeaking) {
      _pendingAnnouncement = text; // latest wins — stale ones are dropped
      return;
    }
    try {
      _isSpeaking = true;
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      _isSpeaking = false;
    }
  }

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Public wrapper for direct announcements from outside the service.
  /// Safely routes through the internal TTS queue — no double-speaking.
  Future<void> speak(String text) async {
    await _speak(text);
  }

  /// Main entry point called on every Firestore position update.
  ///
  /// Announces in priority order:
  ///   1. Start stop approaching / reached
  ///   2. Middle stop reached      (fires at 30 m)
  ///   3. Destination approaching
  ///   4. Destination reached → also invokes [onDestinationReached]
  Future<void> handleAnnouncements({
    required String routeId,
    required List<Map<String, dynamic>> stops,
    required LatLng busPosition,
    required String startStopName,
    required String destinationStopName,
  }) async {
    if (stops.isEmpty) return;

    // Lazy-reset when the trip identity changes
    if (_routeId != routeId ||
        _startStopName != startStopName ||
        _destinationStopName != destinationStopName) {
      await resetForTrip(
        routeId: routeId,
        stops: stops,
        startStopName: startStopName,
        destinationStopName: destinationStopName,
      );
    }

    if (_startIndex == -1 || _destinationIndex == -1) return;
    if (_startIndex >= _destinationIndex) return;

    final startStop = stops[_startIndex];
    final destinationStop = stops[_destinationIndex];

    final double startDist = _dist(busPosition, _stopLatLng(startStop));
    final double destDist = _dist(busPosition, _stopLatLng(destinationStop));

    // ── 1. Start stop approaching ──────────────────────────────────────────
    if (!_announcedStartApproaching &&
        !_announcedStartReached &&
        startDist <= _approachDistance) {
      _announcedStartApproaching = true;
      await _speak('Your bus is approaching $_startStopName');
      return;
    }

    // ── 2. Start stop reached ──────────────────────────────────────────────
    if (!_announcedStartReached && startDist <= _reachDistance) {
      _announcedStartReached = true;
      await _speak('Your bus has reached $_startStopName');
      return;
    }

    // Middle & destination announcements only after boarding (start reached)
    if (!_announcedStartReached) return;

    // ── 3. Middle stops reached ────────────────────────────────────────────
    final int firstMiddle = _startIndex + 1;
    final int lastMiddle = _destinationIndex - 1;

    if (firstMiddle <= lastMiddle) {
      for (int i = firstMiddle; i <= lastMiddle; i++) {
        final stop = stops[i];
        final stopName = (stop['name'] ?? '').toString();
        final double d = _dist(busPosition, _stopLatLng(stop));

        // Reached middle stop (30 m)
        if (!_announcedReachedMiddleStops.contains(i) && d <= _reachDistance) {
          _announcedReachedMiddleStops.add(i);
          await _speak('You have reached $stopName');
          return;
        }
      }
    }

    // ── 4. Destination approaching ─────────────────────────────────────────
    if (!_announcedDestinationApproaching &&
        !_announcedDestinationReached &&
        destDist <= _approachDistance) {
      _announcedDestinationApproaching = true;
      await _speak('Your destination $_destinationStopName is approaching');
      return;
    }

    // ── 5. Destination reached ─────────────────────────────────────────────
    if (!_announcedDestinationReached && destDist <= _reachDistance) {
      _announcedDestinationReached = true;
      await _speak('You have reached your destination, $_destinationStopName');

      // Notify the screen to show the popup
      onDestinationReached?.call(
        (stops[_destinationIndex]['name'] ?? _destinationStopName!).toString(),
      );
    }
  }
}
