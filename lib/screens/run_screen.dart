import 'dart:async';
 
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:login_firebase/services/api_service.dart';
import 'package:login_firebase/models/run.dart';
import 'package:login_firebase/screens/run_history_screen.dart';
import 'package:login_firebase/services/location_service.dart';
import 'package:login_firebase/services/run_tracker.dart';
import 'package:login_firebase/widgets/run_widgets.dart';
 
/// [Materi 12] Pelacak lari: Siap lari → Sedang lari ⇄ Jeda → Ringkasan → Simpan.
///
/// Pembagian tugas:
///   • LocationService → izin & aliran titik GPS (plugin geolocator)
///   • RunTracker      → menghitung jarak, waktu, pace, split (Dart murni)
///   • ApiService      → POST /api/me/runs saat Simpan
///   • Halaman ini     → hanya menampilkan & meneruskan tombol
class RunScreen extends StatefulWidget {
  const RunScreen({super.key});
 
  @override
  State<RunScreen> createState() => _RunScreenState();
}
 
class _RunScreenState extends State<RunScreen> {
  final _tracker = RunTracker();
  var _map = MapController();
  bool _mapReady = false;
 
  StreamSubscription<Position>? _gpsSub;
  Timer? _ticker; // memperbarui jam setiap detik
  Position? _position; // posisi GPS terakhir
  LocationProblem? _problem;
  bool _checking = true;
  bool _saving = false;
 
  String? _street; // nama jalan sekarang (papan nama di atas)
  String? _startLabel; // nama jalan saat Start
  DateTime _lastStreetLookup = DateTime(2000);
 
  RunStatus get _status => _tracker.status;
 
  @override
  void initState() {
    super.initState();
    _prepareGps();
  }
 
  @override
  void dispose() {
    _gpsSub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }
 
  // ------------------------------------------------------------ GPS
 
  /// 1. Cek izin, 2. tampilkan posisi terakhir, 3. dengarkan GPS (mode biasa)
  Future<void> _prepareGps() async {
    setState(() => _checking = true);
    final problem = await LocationService.check();
    if (!mounted) return;
    setState(() {
      _problem = problem;
      _checking = false;
    });
    if (problem != null) return;
 
    final last = await LocationService.lastKnown();
    if (last != null && mounted && _position == null) _onPosition(last);
    _listen(background: false);
  }
 
  /// Ganti aliran GPS. background: true saat lari (notifikasi "Sedang lari").
  void _listen({required bool background}) {
    _gpsSub?.cancel();
    _gpsSub = LocationService.positions(background: background).listen(
      _onPosition,
      onError: (Object e) {
        debugPrint('[GPS] $e');
        if (mounted) setState(() => _problem = LocationProblem.gpsOff);
      },
    );
  }
 
  void _onPosition(Position pos) {
    // Titik diteruskan ke RunTracker; ia sendiri yang memutuskan dipakai atau tidak
    _tracker.addPosition(pos.latitude, pos.longitude, accuracy: pos.accuracy);
    setState(() => _position = pos);
 
    if (_mapReady) {
      _map.move(LatLng(pos.latitude, pos.longitude), _map.camera.zoom);
    }
    // Nama jalan: paling sering 1x per 45 detik (hemat kuota & baterai)
    if (DateTime.now().difference(_lastStreetLookup).inSeconds > 45) {
      _lastStreetLookup = DateTime.now();
      LocationService.streetName(pos.latitude, pos.longitude).then((name) {
        if (mounted && name != null) setState(() => _street = name);
      });
    }
  }
 
  // ------------------------------------------------------------ TOMBOL
 
  Future<void> _start() async {
    _tracker.start();
    _startLabel = _street;
    _listen(background: true);
    _startTicker();
    // Titik awal = posisi sekarang (jika akurat)
    if (_position != null) _tracker.addPosition(_position!.latitude, _position!.longitude, accuracy: _position!.accuracy);
    setState(() {});
  }
 
  void _togglePause() {
    setState(() => _status == RunStatus.lari ? _tracker.pause() : _tracker.resume());
  }
 
  void _finish() {
    _tracker.finish();
    _ticker?.cancel();
    _mapReady = false; // peta lama diganti peta ringkasan
    _listen(background: false); // notifikasi "Sedang lari" hilang
    setState(() {});
  }
 
  void _resumeFromSummary() {
    _tracker.resume();
    _map = MapController(); // peta lari dibuat ulang → controller baru
    _listen(background: true);
    _startTicker();
    setState(() {});
  }
 
  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }
 
  Future<void> _save() async {
    if (!_tracker.canSave) {
      _snack('Lari terlalu pendek untuk disimpan (minimal 10 meter).');
      return;
    }
    setState(() => _saving = true);
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'anon';
    // client_id tetap sama walau Simpan ditekan berkali-kali → tidak dobel di server
    final run = _tracker.toNewRun(
      clientId: '$uid-${_tracker.startedAt!.millisecondsSinceEpoch}',
      startLabel: _startLabel,
    );
    try {
      await ApiService.saveRun(run);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RunHistoryScreen()));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      // Data lari TIDAK hilang: masih ada di memori, user bisa menekan Simpan lagi
      _snack('Gagal menyimpan: ${e.message}', retry: _save);
    }
  }
 
  Future<void> _openHistory() =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => const RunHistoryScreen(openedFromTracker: true)));
 
  void _snack(String text, {VoidCallback? retry}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      action: retry == null ? null : SnackBarAction(label: 'Coba lagi', onPressed: retry),
    ));
  }
 
  /// Tombol kembali saat sedang lari → tanya dulu, data belum disimpan
  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Keluar dari pelacak?'),
        content: const Text('Lari ini belum disimpan dan akan hilang.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Keluar')),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }
 
  // ------------------------------------------------------------ TAMPILAN
 
  @override
  Widget build(BuildContext context) {
    final pos = _position == null ? null : LatLng(_position!.latitude, _position!.longitude);
    final done = _status == RunStatus.selesai;
    return PopScope(
      canPop: _status == RunStatus.siap,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: RunColors.ground,
        body: LayoutBuilder(builder: (context, box) {
          final mapHeight = done ? box.maxHeight * 0.4 : box.maxHeight;
          return Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: mapHeight,
                child: RunMap(
                  // key berubah saat ringkasan → peta dibuat ulang & memuat seluruh jalur
                  key: ValueKey(done),
                  controller: done ? null : _map,
                  points: _tracker.points,
                  kmMarkers: _tracker.kmMarkers,
                  current: done ? null : pos,
                  fitRoute: done,
                  fitPadding: const EdgeInsets.fromLTRB(32, 60, 32, 48),
                  onReady: done ? null : () => _mapReady = true,
                ),
              ),
              if (_status == RunStatus.siap) ..._ready(),
              if (_status == RunStatus.lari || _status == RunStatus.jeda) ..._active(),
              if (done) _summary(top: mapHeight - 24),
            ],
          );
        }),
      ),
    );
  }
 
  /// Layar 1 — Siap lari
  List<Widget> _ready() {
    final (String gpsText, Color gpsColor) = switch (_position?.accuracy) {
      final double a when a <= 20 => ('GPS akurat', RunColors.green),
      final double a => ('GPS lemah (±${a.round()} m)', Colors.orange.shade800),
      null => ('Mencari GPS…', RunColors.paused),
    };
    return [
      Positioned(
        left: 16,
        right: 16,
        top: 0,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                MapChip(
                  onTap: () => Navigator.maybePop(context),
                  child: const Icon(Icons.arrow_back, size: 20, semanticLabel: 'Kembali'),
                ),
                const SizedBox(width: 8),
                MapChip(
                  child: Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: gpsColor, shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Text(gpsText),
                  ]),
                ),
                const Spacer(),
                MapChip(
                  onTap: _openHistory,
                  child: const Row(children: [Icon(Icons.history, size: 18), SizedBox(width: 8), Text('Riwayat')]),
                ),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: RunSheet(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Siap lari?', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, height: 1, color: RunColors.ink)),
              const SizedBox(height: 8),
              Text(
                _problem?.message ??
                    '${_street != null ? 'Mulai dari $_street. ' : ''}Jarak dihitung sejak Anda menekan Start.',
                style: TextStyle(fontSize: 17, color: _problem != null ? Colors.red.shade800 : RunColors.muted),
              ),
              const SizedBox(height: 24),
              if (_problem != null)
                RunButton(label: _problem!.action, fontSize: 20, onPressed: _fixProblem)
              else
                RunButton(
                  label: 'Start',
                  fontSize: 32,
                  height: 76,
                  busy: _checking,
                  // Tunggu titik GPS pertama agar titik awal tepat
                  onPressed: _position == null ? null : _start,
                ),
            ],
          ),
        ),
      ),
    ];
  }
 
  Future<void> _fixProblem() async {
    switch (_problem) {
      case LocationProblem.gpsOff:
        await LocationService.openLocationSettings();
      case LocationProblem.deniedForever:
        await LocationService.openAppSettings();
      case LocationProblem.denied || null:
        break;
    }
    await _prepareGps(); // cek ulang setelah kembali dari pengaturan
  }
 
  /// Layar 2 & 3 — Sedang lari / Jeda
  List<Widget> _active() {
    final paused = _status == RunStatus.jeda;
    return [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(child: _StreetPlate(text: paused ? 'Lari dijeda' : (_street ?? 'Sedang lari'), paused: paused)),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: RunSheet(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(formatJarak(_tracker.distanceM),
                        style: runNumber(112, color: paused ? RunColors.paused : RunColors.ink)),
                    const SizedBox(width: 10),
                    Text('km', style: runNumber(34, color: paused ? RunColors.paused : RunColors.ink)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: RunStat(value: formatDurasi(_tracker.elapsedS), label: 'Waktu')),
                  Expanded(child: RunStat(value: formatPace(_tracker.currentPaceS), label: 'Pace kini /km')),
                  Expanded(child: RunStat(value: formatPace(_tracker.avgPaceS), label: 'Rata-rata /km')),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: RunButton(label: paused ? 'Lanjut' : 'Jeda', outlined: true, onPressed: _togglePause),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: RunButton(label: 'Finish', color: RunColors.finish, fontSize: 30, onPressed: _finish),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ];
  }
 
  /// Layar 4 — Ringkasan setelah Finish
  Widget _summary({required double top}) {
    final started = _tracker.startedAt ?? DateTime.now();
    return Positioned(
      left: 0,
      right: 0,
      top: top,
      bottom: 0,
      child: RunSheet(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Lari selesai', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      Text(formatTanggalLari(started), style: const TextStyle(fontSize: 15, color: RunColors.muted)),
                    ],
                  ),
                ),
                Text(formatJarak(_tracker.distanceM), style: runNumber(68)),
                const SizedBox(width: 6),
                Text('km', style: runNumber(24)),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: const BoxDecoration(
                border: Border.symmetric(horizontal: BorderSide(color: RunColors.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: RunStat(
                        value: formatDurasi(_tracker.elapsedS), label: 'Waktu lari', align: CrossAxisAlignment.start),
                  ),
                  Expanded(
                    child: RunStat(
                        value: formatPace(_tracker.avgPaceS),
                        label: 'Pace rata-rata /km',
                        align: CrossAxisAlignment.start),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text('Pace tiap kilometer', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Expanded(child: SingleChildScrollView(child: SplitBars(splits: _tracker.allSplits))),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: RunButton(
                      label: 'Lanjut lari', outlined: true, height: 56, fontSize: 17, onPressed: _saving ? null : _resumeFromSummary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: RunButton(label: 'Simpan', height: 56, fontSize: 18, busy: _saving, onPressed: _save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
 
/// Papan nama jalan hijau (seperti rambu jalan) — gelap saat jeda
class _StreetPlate extends StatelessWidget {
  final String text;
  final bool paused;
 
  const _StreetPlate({required this.text, required this.paused});
 
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: paused ? RunColors.ink : RunColors.green,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [BoxShadow(color: Color(0x3814231C), blurRadius: 10, offset: Offset(0, 2))],
      ),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.fromLTRB(18, 5, 18, 7),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white, width: 2),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
      ),
    );
  }
}
