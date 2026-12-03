import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account/account.dart';
import 'ble/link.dart';
import 'fleet/fleet_feed.dart';
import 'gateway/clock.dart';
import 'gateway/record.dart';
import 'gateway/sqlite_store.dart';
import 'gateway/uploader.dart';
import 'gen/config.dart';
import 'gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import 'update/update_service.dart';

/// Build-time defaults (tools/app.sh passes them per environment).
const _defaultApiUrl = String.fromEnvironment('API_BASE_URL');
const _defaultToken = String.fromEnvironment('INGEST_TOKEN');
const _appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');

enum LinkState { idle, scanning, connecting, connected, reconnecting }

/// The driver app's session: BLE link to the remembered module, the local
/// queue, the uploader, the foreground service. The UI listens to it.
class Session extends ChangeNotifier {
  Session({FlutterReactiveBle? ble}) : ble = ble ?? FlutterReactiveBle();

  final FlutterReactiveBle ble;
  static const _android = MethodChannel('fleetpulse/session');

  late final SharedPreferences _prefs;
  late final OutboxStore store;
  late final Uploader uploader;
  final ClockAnchors clock = ClockAnchors();

  LinkState state = LinkState.idle;
  final Map<String, DiscoveredDevice> found = {};
  String? moduleId; // remembered BLE id
  String? moduleName;
  int? mtu;
  DeviceInfo? info;
  Summary? lastSummary;
  OutboxStatus? outbox;
  final List<Event> recentEvents = [];
  final Map<int, DateTime> eventSeenAt = {}; // seq -> when the phone got it
  int queued = 0;
  String? error;

  // Monitor page: the acceleration chart, the current trip
  final List<Summary> history = []; // last gateway.monitor.chart_window_s summaries
  DateTime? lastSummaryAt;
  DateTime? tripStartedAt;
  double tripDistanceM = 0;
  int tripEvents = 0;

  // Map page: the fleet from the API
  late final FleetFeed fleet;

  // The driver signed in on this phone (null: the sign-in page shows first)
  DriverAccount? account;
  File? photoFile; // the local copy of the driver's photo
  int photoVersion = 0; // bumps on a new photo (image caches)
  late final AccountService accounts;
  bool started = false;

  // Self-update (spec §7.2, as in telemetry_poc)
  late final UpdateService updates;
  AppRelease? release; // a newer APK on the server
  double? updateProgress; // 0..1 while downloading
  int appBuild = 0;
  Timer? _updateTimer;

  ModuleLink? _link;
  StreamSubscription<ConnectionStateUpdate>? _conn;
  final List<StreamSubscription<Object>> _subs = [];
  StreamSubscription<DiscoveredDevice>? _scan;
  Timer? _reconnect;
  int _reconnectMs = gateway.reconnect.initialBackoffMs;
  Future<void> _commands = Future.value();

  String get apiUrl => _prefs.getString('api_url') ?? _defaultApiUrl;
  String get token => _prefs.getString('ingest_token') ?? _defaultToken;

  Future<void> start() async {
    _prefs = await SharedPreferences.getInstance();
    try {
      store = await SqliteOutboxStore.open();
    } on Exception catch (e) {
      error = 'local queue unavailable, using memory: $e';
      store = MemoryOutboxStore();
    }
    uploader = Uploader(
      store: store,
      clock: clock,
      client: http.Client(),
      baseUrl: apiUrl,
      token: token,
      gatewayName: 'app/$_appVersion',
      onAcked: _onAcked,
    )..start();
    queued = await store.count();
    accounts = AccountService(http.Client());
    final saved = _prefs.getString('account');
    if (saved != null) account = DriverAccount.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    uploader.driverId = account?.id;
    final photo = File('${(await getApplicationDocumentsDirectory()).path}/driver_photo.jpg');
    if (photo.existsSync()) photoFile = photo;
    started = true;
    updates = UpdateService(http.Client());
    fleet = FleetFeed(http.Client(), notifyListeners, () => token)..start(apiUrl);
    appBuild = await UpdateService.currentBuild();
    unawaited(checkForUpdate());
    _updateTimer = Timer.periodic(Duration(milliseconds: gateway.update.checkPeriodMs), (_) => checkForUpdate());
    moduleId = _prefs.getString('module_id');
    moduleName = _prefs.getString('module_name');
    notifyListeners();
    if (await _permissions() && moduleId != null) _connect();
  }

  Future<bool> _permissions() async {
    try {
      return await _android.invokeMethod<bool>('requestPermissions') ?? false;
    } on PlatformException catch (e) {
      error = 'permissions: ${e.message}';
      notifyListeners();
      return false;
    }
  }

  /// Sign in (or change the account): the server knows the driver by phone.
  /// Returns an error text or null.
  Future<String?> saveAccount({required String phone, required String name, Uint8List? photo}) async {
    try {
      var a = await accounts.register(apiUrl, token, phone.trim(), name.trim());
      if (photo != null) {
        await accounts.uploadPhoto(apiUrl, token, a.id, photo);
        final f = File('${(await getApplicationDocumentsDirectory()).path}/driver_photo.jpg');
        await f.writeAsBytes(photo, flush: true);
        photoFile = f;
        photoVersion++;
        a = a.withPhoto();
      }
      account = a;
      await _prefs.setString('account', jsonEncode(a.toJson()));
      uploader.driverId = a.id;
      notifyListeners();
      return null;
    } on Exception catch (e) {
      return 'Could not save: $e';
    }
  }

  Future<void> saveSettings(String url, String tokenValue) async {
    await _prefs.setString('api_url', url.trim());
    await _prefs.setString('ingest_token', tokenValue.trim());
    uploader
      ..baseUrl = apiUrl
      ..token = token
      ..networkRestored();
    fleet.start(apiUrl);
    notifyListeners();
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    fleet.stop();
    _reconnect?.cancel();
    uploader.stop();
    _dropLink();
    super.dispose();
  }

  // ---- self-update --------------------------------------------------------

  /// Asks the server for a newer build; returns what the check found.
  Future<String> checkForUpdate() async {
    final (r, status) = await updates.check(apiUrl);
    release = r;
    notifyListeners();
    return status;
  }

  /// Download, verify, open the installer. Returns an error text or null.
  Future<String?> installUpdate() async {
    final r = release;
    if (r == null || updateProgress != null) return null;
    updateProgress = 0;
    notifyListeners();
    try {
      final apk = await updates.download(apiUrl, r, (p) {
        updateProgress = p;
        notifyListeners();
      });
      return await UpdateService.install(apk) ? null : 'The installer did not open';
    } on Exception catch (e) {
      return 'Update failed: $e';
    } finally {
      updateProgress = null;
      notifyListeners();
    }
  }

  // ---- scanning and choosing a module ------------------------------------

  Future<void> scan() async {
    if (!await _permissions()) return;
    await _scan?.cancel();
    found.clear();
    state = LinkState.scanning;
    notifyListeners();
    _scan = ble
        .scanForDevices(withServices: [ModuleLink.service])
        .listen(
          (d) {
            found[d.id] = d;
            notifyListeners();
          },
          onError: (Object e) {
            error = 'scan: $e';
            notifyListeners();
          },
        );
    Timer(Duration(milliseconds: gateway.ble.scanTimeoutMs), stopScan);
  }

  Future<void> stopScan() async {
    await _scan?.cancel();
    _scan = null;
    if (state == LinkState.scanning) state = moduleId == null ? LinkState.idle : LinkState.reconnecting;
    notifyListeners();
  }

  Future<void> choose(DiscoveredDevice d) async {
    await stopScan();
    await _disconnect();
    moduleId = d.id;
    moduleName = d.name;
    await _prefs.setString('module_id', d.id);
    await _prefs.setString('module_name', d.name);
    _reconnectMs = gateway.reconnect.initialBackoffMs;
    _connect();
  }

  Future<void> forget() async {
    await _disconnect();
    moduleId = moduleName = null;
    await _prefs.remove('module_id');
    await _prefs.remove('module_name');
    state = LinkState.idle;
    await _service('stop');
    notifyListeners();
  }

  // ---- connection ---------------------------------------------------------

  void _connect() {
    final id = moduleId;
    if (id == null) return;
    _reconnect?.cancel();
    state = LinkState.connecting;
    notifyListeners();
    final link = ModuleLink(ble, id);
    _link = link;
    _conn = link.connect().listen((u) {
      switch (u.connectionState) {
        case DeviceConnectionState.connected:
          _onConnected(link);
        case DeviceConnectionState.disconnected:
          _onLost(u.failure?.message);
        default:
          break;
      }
    }, onError: (Object e) => _onLost(e.toString()));
  }

  Future<void> _onConnected(ModuleLink link) async {
    try {
      mtu = await link.requestMtu();
      final (i, start, end) = await link.readInfo();
      info = i;
      clock.measure(
        seqEpoch: i.seqEpoch,
        bootId: i.bootId,
        uptimeMs: i.uptimeMs.toInt(),
        readStartMs: start,
        readEndMs: end,
      );
      uploader.identity = ModuleIdentity(deviceId: i.deviceId, seqEpoch: i.seqEpoch, bootId: i.bootId);
      await _command((l) => l.timeSync());
      _subs
        ..add(link.events().listen(_onEvent, onError: (Object e) => _onLost('events: $e')))
        ..add(link.summaries().listen(_onSummary, onError: (Object e) => _onLost('summaries: $e')))
        ..add(
          link.status().listen((s) {
            outbox = s;
            notifyListeners();
          }, onError: (_) {}),
        );
      state = LinkState.connected;
      error = null;
      _reconnectMs = gateway.reconnect.initialBackoffMs;
      await _service('start');
      notifyListeners();
    } on Exception catch (e) {
      _onLost('set-up: $e');
    }
  }

  void _onLost(String? why) {
    if (state == LinkState.idle) return;
    error = why;
    _dropLink();
    state = LinkState.reconnecting;
    _reconnect?.cancel();
    _reconnect = Timer(Duration(milliseconds: _reconnectMs), _connect);
    _reconnectMs = min((_reconnectMs * gateway.reconnect.multiplier).round(), gateway.reconnect.maxBackoffMs);
    _updateService();
    notifyListeners();
  }

  void _dropLink() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _conn?.cancel();
    _conn = null;
    _link = null;
  }

  Future<void> _disconnect() async {
    _reconnect?.cancel();
    _dropLink();
  }

  // ---- data ---------------------------------------------------------------

  Future<void> _onEvent(Event e) async {
    final fresh = await store.add(
      Record(
        kind: RecordKind.event,
        seqEpoch: e.seqEpoch,
        seq: e.seq,
        bootId: e.bootId,
        uptimeMs: e.uptimeMs.toInt(),
        bytes: e.writeToBuffer(),
        receivedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (fresh) {
      eventSeenAt[e.seq] = DateTime.now();
      recentEvents.insert(0, e);
      if (recentEvents.length > gateway.monitor.eventsShown) recentEvents.removeLast();
      if (e.type == EventType.TRIP_START) {
        tripStartedAt = DateTime.now();
        tripDistanceM = 0;
        tripEvents = 0;
      } else if (e.severity != Severity.INFO && tripStartedAt != null) {
        tripEvents++;
      }
    }
    uploader.eventQueued();
    await _refreshQueue();
  }

  Future<void> _onSummary(Summary s) async {
    final epoch = info?.seqEpoch;
    if (epoch == null) return;
    await store.add(
      Record(
        kind: RecordKind.summary,
        seqEpoch: epoch, // summaries carry no epoch: it is the connected module's
        seq: s.seq,
        bootId: s.bootId,
        uptimeMs: s.uptimeMs.toInt(),
        bytes: s.writeToBuffer(),
        receivedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    lastSummary = s;
    lastSummaryAt = DateTime.now();
    history.add(s);
    final keep = gateway.monitor.chartWindowS * 1000 ~/ device.summary.periodMs;
    if (history.length > keep) history.removeRange(0, history.length - keep);
    final inTrip = s.tripState == TripState.IN_TRIP || s.tripState == TripState.STOPPING;
    if (inTrip) {
      tripStartedAt ??= DateTime.now(); // joined a trip already running
      if (s.hasGps()) tripDistanceM += s.gps.speedMps * s.windowMs / 1000;
    } else {
      tripStartedAt = null;
    }
    await store.trim(gateway.queue.maxRecords);
    await _refreshQueue();
    _updateService();
  }

  Future<void> _refreshQueue() async {
    queued = await store.count();
    notifyListeners();
  }

  void _onAcked(int epoch, int events, int summaries) {
    _refreshQueue();
    if (state == LinkState.connected && info?.seqEpoch == epoch) {
      _command((l) => l.ack(events, summaries));
    }
  }

  /// Commands are serialised: a write and its result read must not interleave.
  Future<CommandResult?> _command(Future<CommandResult> Function(ModuleLink) run) {
    final link = _link;
    if (link == null) return Future.value(null);
    final next = _commands
        .then((_) => run(link))
        .then<CommandResult?>(
          (r) => r,
          onError: (Object e) {
            error = 'command: $e';
            notifyListeners();
            return null;
          },
        );
    _commands = next;
    return next;
  }

  /// Health check: a TIME_SYNC round trip.
  Future<bool> pingModule() async => (await _command((l) => l.timeSync()))?.ok ?? false;

  bool get clockOffsetKnown => info != null && clock.offset(info!.seqEpoch, info!.bootId) != null;

  /// Health check: GET /ready; null when ready, else the reason.
  Future<String?> serverReady() async {
    if (apiUrl.isEmpty) return 'no server set';
    try {
      final r = await http.get(Uri.parse('${Uri.parse(apiUrl).origin}/ready')).timeout(const Duration(seconds: 5));
      return r.statusCode == 200 ? null : 'HTTP ${r.statusCode}';
    } on Exception catch (e) {
      return e.toString();
    }
  }

  /// Developer panel (spec §7.2).
  Future<CommandResult?> send(Command c) => _command((l) => l.command(c));

  // ---- foreground service -------------------------------------------------

  String _statusText() {
    final s = lastSummary;
    final trip = s == null ? '' : ' · ${s.tripState.name.replaceAll('_', ' ').toLowerCase()}';
    return switch (state) {
      LinkState.connected => '${moduleName ?? 'Module'} connected$trip · queue $queued',
      LinkState.reconnecting || LinkState.connecting => 'Reconnecting to ${moduleName ?? 'module'} · queue $queued',
      _ => 'Not connected',
    };
  }

  String? _shownText;

  void _updateService() {
    if (state == LinkState.idle) return;
    if (_statusText() != _shownText) _service('update');
  }

  Future<void> _service(String method) async {
    try {
      final text = _statusText();
      await _android.invokeMethod<void>(method == 'stop' ? 'stopService' : 'startService', {'text': text});
      _shownText = method == 'stop' ? null : text;
    } on PlatformException catch (e) {
      error = 'foreground service: ${e.message}';
    }
  }
}
