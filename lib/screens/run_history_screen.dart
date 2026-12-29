import 'package:flutter/material.dart';
import 'package:login_firebase/services/api_service.dart';
import 'package:login_firebase/models/run.dart';
import 'package:login_firebase/screens/run_detail_screen.dart';
import 'package:login_firebase/screens/run_screen.dart';
import 'package:login_firebase/widgets/run_widgets.dart';
 
/// [Materi 12] Riwayat lari user yang login — data dari GET /api/me/runs.
///
/// Riwayat disimpan di SERVER (MySQL), bukan di HP: login di HP lain →
/// riwayat yang sama tetap muncul. Daftar dimuat per halaman (20 lari),
/// "Muat lebih banyak" memakai `?before_id=` (id lari terakhir di daftar).
class RunHistoryScreen extends StatefulWidget {
  /// true jika dibuka dari tombol "Riwayat" di pelacak (pelacak masih terbuka di belakang)
  final bool openedFromTracker;
 
  const RunHistoryScreen({super.key, this.openedFromTracker = false});
 
  @override
  State<RunHistoryScreen> createState() => _RunHistoryScreenState();
}
 
class _RunHistoryScreenState extends State<RunHistoryScreen> {
  final List<RunSummary> _runs = [];
  RunTotals _totals = const RunTotals();
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
 
  @override
  void initState() {
    super.initState();
    _load();
  }
 
  /// Muat halaman pertama (juga dipakai tarik-untuk-refresh)
  Future<void> _load() async {
    setState(() {
      _loading = _runs.isEmpty;
      _error = null;
    });
    try {
      final page = await ApiService.getRuns();
      if (!mounted) return;
      setState(() {
        _runs
          ..clear()
          ..addAll(page.items);
        _totals = page.totals;
        _hasMore = page.hasMore;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
 
  Future<void> _loadMore() async {
    if (_loadingMore || _runs.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await ApiService.getRuns(beforeId: _runs.last.id);
      if (!mounted) return;
      setState(() {
        _runs.addAll(page.items);
        _hasMore = page.hasMore;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }
 
  Future<void> _openDetail(RunSummary run) async {
    final deleted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => RunDetailScreen(summary: run)),
    );
    if (deleted == true) _load();
  }
 
  /// "Lari baru": jika halaman ini dibuka dari pelacak, cukup kembali ke sana;
  /// jika tidak, ganti halaman ini dengan pelacak (tidak menumpuk halaman).
  void _newRun() {
    if (widget.openedFromTracker) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RunScreen()));
    }
  }
 
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back),
                  tooltip: 'Kembali',
                  style: IconButton.styleFrom(padding: EdgeInsets.zero),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Expanded(
                    child: Text('Riwayat', style: TextStyle(fontSize: 40, height: 1, fontWeight: FontWeight.w800)),
                  ),
                  Text.rich(TextSpan(
                    style: const TextStyle(fontSize: 16, color: RunColors.muted),
                    children: [
                      const TextSpan(text: 'Total '),
                      TextSpan(
                        text: '${formatJarak(_totals.totalDistanceM)} km',
                        style: const TextStyle(color: RunColors.ink, fontWeight: FontWeight.w600),
                      ),
                    ],
                  )),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${_totals.totalRuns} lari • ${formatDurasi(_totals.totalDurationS)} • '
                '7 hari terakhir ${formatJarak(_totals.weekDistanceM)} km',
                style: const TextStyle(color: RunColors.muted),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: RunColors.line),
              Expanded(child: _list()),
              const SizedBox(height: 12),
              RunButton(label: 'Lari baru', height: 60, fontSize: 19, onPressed: _newRun),
            ],
          ),
        ),
      ),
    );
  }
 
  Widget _list() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _runs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 56, color: Colors.grey),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            TextButton(onPressed: _load, child: const Text('Coba lagi')),
          ],
        ),
      );
    }
    if (_runs.isEmpty) {
      return const Center(
        child: Text('Belum ada lari tersimpan.\nTekan "Lari baru" untuk mulai.',
            textAlign: TextAlign.center, style: TextStyle(color: RunColors.muted)),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: _runs.length + (_hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const Divider(height: 1, color: RunColors.line),
        itemBuilder: (context, i) {
          if (i == _runs.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: _loadingMore
                  ? const Center(child: CircularProgressIndicator())
                  : TextButton(onPressed: _loadMore, child: const Text('Muat lebih banyak')),
            );
          }
          return RunTile(run: _runs[i], onTap: () => _openDetail(_runs[i]));
        },
      ),
    );
  }
}
 
/// Satu baris riwayat: gambar jalur + tanggal + jarak + waktu & pace
class RunTile extends StatelessWidget {
  final RunSummary run;
  final VoidCallback onTap;
 
  const RunTile({super.key, required this.run, required this.onTap});
 
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            RouteThumbnail(points: run.preview),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(formatTanggalLari(run.startedAt), style: const TextStyle(fontSize: 15, color: RunColors.muted)),
                  const SizedBox(height: 4),
                  Text('${formatJarak(run.distanceM)} km', style: runNumber(32)),
                  const SizedBox(height: 4),
                  Text('${formatDurasi(run.durationS)}, pace ${formatPace(run.avgPaceS)} /km',
                      style: const TextStyle(fontSize: 15)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.black38),
          ],
        ),
      ),
    );
  }
}
