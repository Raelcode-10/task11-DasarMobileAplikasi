import 'package:flutter/material.dart';
import 'package:login_firebase/services/api_service.dart';
import 'package:login_firebase/models/run.dart';
import 'package:login_firebase/services/run_tracker.dart';
import 'package:login_firebase/widgets/run_widgets.dart';
 
/// [Materi 12] Detail satu lari — GET /api/me/runs/{id} (jalur lengkap).
///
/// Ringkasan dari daftar ([summary]) langsung ditampilkan, sambil menunggu
/// titik GPS lengkap dari server. Mengembalikan true jika lari dihapus.
class RunDetailScreen extends StatefulWidget {
  final RunSummary summary;
 
  const RunDetailScreen({super.key, required this.summary});
 
  @override
  State<RunDetailScreen> createState() => _RunDetailScreenState();
}
 
class _RunDetailScreenState extends State<RunDetailScreen> {
  late Future<RunDetail> _future;
 
  @override
  void initState() {
    super.initState();
    _future = ApiService.getRun(widget.summary.id);
  }
 
  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Hapus lari ini?'),
        content: const Text('Data jarak, waktu, dan jalurnya akan dihapus dari server.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ApiService.deleteRun(widget.summary.id);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
 
  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(formatTanggalLari(s.startedAt)),
        actions: [IconButton(tooltip: 'Hapus', onPressed: _delete, icon: const Icon(Icons.delete_outline))],
      ),
      body: FutureBuilder<RunDetail>(
        future: _future,
        builder: (context, snap) {
          final detail = snap.data;
          // Sebelum detail datang, gambar jalur ringkas (preview) dulu
          final points = detail?.points ?? s.preview;
          return ListView(
            children: [
              SizedBox(
                height: 300,
                child: RunMap(
                  key: ValueKey(detail != null),
                  points: points,
                  kmMarkers: detail == null ? const [] : RunTracker.kmMarkersOf(points),
                  fitRoute: true,
                ),
              ),
              if (snap.hasError)
                MaterialBanner(
                  content: Text('Jalur lengkap gagal dimuat: ${snap.error}'),
                  actions: [
                    TextButton(
                      onPressed: () => setState(() => _future = ApiService.getRun(s.id)),
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatJam(s.startedAt)} – ${formatJam(s.finishedAt)}'
                      '${s.startLabel != null ? '  •  ${s.startLabel}' : ''}',
                      style: const TextStyle(fontSize: 15, color: RunColors.muted),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(formatJarak(s.distanceM), style: runNumber(72)),
                        const SizedBox(width: 6),
                        Text('km', style: runNumber(26)),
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
                                value: formatDurasi(s.durationS), label: 'Waktu lari', align: CrossAxisAlignment.start),
                          ),
                          Expanded(
                            child: RunStat(
                                value: formatPace(s.avgPaceS),
                                label: 'Pace rata-rata /km',
                                align: CrossAxisAlignment.start),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Pace tiap kilometer', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    SplitBars(splits: s.splits),
                    if (detail != null) ...[
                      const SizedBox(height: 16),
                      Text('${detail.points.length} titik GPS tersimpan',
                          style: const TextStyle(fontSize: 13, color: RunColors.muted)),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
