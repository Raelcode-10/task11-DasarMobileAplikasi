import 'dart:math' as math;
 
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng; // latlong2 juga punya kelas Path → ambil LatLng saja
import 'package:login_firebase/models/run.dart';
import 'package:url_launcher/url_launcher.dart';
 
/// [Materi 12] Warna & widget pelacak lari (mengikuti desain "Pelacak lari").
 
class RunColors {
  RunColors._();
  static const ground = Color(0xFFE6EAE3); // latar peta / gambar kecil
  static const ink = Color(0xFF14231C); // teks utama
  static const muted = Color(0xFF46534B); // teks keterangan
  static const green = Color(0xFF0B6B45); // tombol Start / Simpan
  static const route = Color(0xFFE8450F); // garis jalur
  static const finish = Color(0xFFC8370A); // tombol Finish
  static const line = Color(0xFFD3DAD2); // garis pemisah
  static const paused = Color(0xFF5C6A61); // angka saat jeda
  static const partial = Color(0xFFA9B5AC); // batang km yang belum penuh
}
 
/// Gaya angka besar: tebal + "tabular figures" (lebar setiap digit sama,
/// sehingga angka yang terus berubah tidak bergoyang).
TextStyle runNumber(double size, {Color color = RunColors.ink, FontWeight weight = FontWeight.w700}) => TextStyle(
      fontSize: size,
      height: 1,
      fontWeight: weight,
      color: color,
      letterSpacing: -size * 0.02,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
 
/// Lembar putih di bawah layar (sudut atas membulat)
class RunSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
 
  const RunSheet({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(24, 24, 24, 24)});
 
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x2414231C), blurRadius: 20, offset: Offset(0, -4))],
      ),
      child: SafeArea(top: false, child: Padding(padding: padding, child: child)),
    );
  }
}
 
/// Kapsul putih kecil di atas peta ("GPS akurat", "Riwayat")
class MapChip extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
 
  const MapChip({super.key, required this.child, this.onTap});
 
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: const Color(0x2914231C),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DefaultTextStyle(
              style: const TextStyle(color: RunColors.ink, fontWeight: FontWeight.w600, fontSize: 15),
              child: Row(mainAxisSize: MainAxisSize.min, children: [child]),
            ),
          ),
        ),
      ),
    );
  }
}
 
/// Angka + label kecil di bawahnya (Waktu, Pace kini, Rata-rata)
class RunStat extends StatelessWidget {
  final String value;
  final String label;
  final double size;
  final CrossAxisAlignment align;
 
  const RunStat({
    super.key,
    required this.value,
    required this.label,
    this.size = 30,
    this.align = CrossAxisAlignment.center,
  });
 
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: align,
      children: [
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: runNumber(size, weight: FontWeight.w600))),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 14, color: RunColors.muted)),
      ],
    );
  }
}
 
/// Tombol besar (Start, Finish, Simpan, ...)
class RunButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final bool outlined;
  final double height;
  final double fontSize;
  final bool busy;
 
  const RunButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = RunColors.green,
    this.outlined = false,
    this.height = 68,
    this.fontSize = 26,
    this.busy = false,
  });
 
  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    final text = busy
        ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
        : Text(label, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700));
    return SizedBox(
      height: height,
      child: outlined
          ? OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: RunColors.ink,
                side: const BorderSide(color: RunColors.ink, width: 2),
                shape: shape,
              ),
              child: text,
            )
          : FilledButton(
              onPressed: busy ? null : onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                disabledBackgroundColor: busy ? color : null,
                shape: shape,
              ),
              child: text,
            ),
    );
  }
}
 
// ================================================================
//  Peta (OpenStreetMap lewat flutter_map, tanpa API key)
// ================================================================
LatLng toLatLng(RunPoint p) => LatLng(p.lat, p.lng);
 
/// Peta dengan jalur lari, titik awal, penanda km, dan posisi sekarang.
class RunMap extends StatelessWidget {
  final List<RunPoint> points;
  final List<RunPoint> kmMarkers;
  final LatLng? current;
  final MapController? controller;
 
  /// true → peta otomatis diperbesar agar seluruh jalur terlihat (halaman detail)
  final bool fitRoute;
  final EdgeInsets fitPadding;
  final VoidCallback? onReady;
 
  static const fallbackCenter = LatLng(-6.2, 106.816666); // Jakarta
 
  const RunMap({
    super.key,
    this.points = const [],
    this.kmMarkers = const [],
    this.current,
    this.controller,
    this.fitRoute = false,
    this.fitPadding = const EdgeInsets.all(40),
    this.onReady,
  });
 
  @override
  Widget build(BuildContext context) {
    final route = points.map(toLatLng).toList();
    final canFit = fitRoute && route.length >= 2;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: current ?? (route.isNotEmpty ? route.last : fallbackCenter),
        initialZoom: 16.5,
        initialCameraFit: canFit ? CameraFit.coordinates(coordinates: route, padding: fitPadding, maxZoom: 17.5) : null,
        backgroundColor: RunColors.ground,
        onMapReady: onReady,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          // Wajib menurut aturan OpenStreetMap: kenalkan nama aplikasi kita
          userAgentPackageName: 'com.example.login_firebase',
        ),
        if (route.length >= 2)
          PolylineLayer(polylines: [
            Polyline(
              points: route,
              strokeWidth: 7,
              color: RunColors.route,
              borderStrokeWidth: 2.5,
              borderColor: Colors.white,
              strokeCap: StrokeCap.round,
              strokeJoin: StrokeJoin.round,
            ),
          ]),
        MarkerLayer(markers: [
          if (route.isNotEmpty) Marker(point: route.first, width: 24, height: 24, child: const _Dot(color: RunColors.green)),
          for (var i = 0; i < kmMarkers.length; i++)
            Marker(point: toLatLng(kmMarkers[i]), width: 24, height: 24, child: _KmBadge(km: i + 1)),
          if (current != null) Marker(point: current!, width: 52, height: 52, child: const _CurrentPosition()),
          if (current == null && fitRoute && route.length >= 2)
            Marker(point: route.last, width: 24, height: 24, child: const _Dot(color: RunColors.ink)),
        ]),
        // Wajib mencantumkan sumber peta (lisensi OpenStreetMap)
        SimpleAttributionLayer.singleLink(
          text: '© OpenStreetMap',
          onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
        ),
      ],
    );
  }
}
 
class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});
 
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
        ),
      );
}
 
class _KmBadge extends StatelessWidget {
  final int km;
  const _KmBadge({required this.km});
 
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
            color: RunColors.ink, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
        alignment: Alignment.center,
        child: Text('$km', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}
 
class _CurrentPosition extends StatelessWidget {
  const _CurrentPosition();
 
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: RunColors.route.withValues(alpha: 0.18), shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
                color: RunColors.route, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
          ),
        ),
      );
}
 
// ================================================================
//  Gambar kecil jalur (daftar Riwayat) — CustomPainter, tanpa peta
// ================================================================
class RouteThumbnail extends StatelessWidget {
  final List<RunPoint> points;
  final double size;
 
  const RouteThumbnail({super.key, required this.points, this.size = 84});
 
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CustomPaint(size: Size.square(size), painter: _RoutePainter(points)),
    );
  }
}
 
class _RoutePainter extends CustomPainter {
  final List<RunPoint> points;
  _RoutePainter(this.points);
 
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = RunColors.ground);
    // "jalan" putih sebagai hiasan latar
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = size.width * 0.06;
    for (final f in [0.29, 0.69]) {
      canvas.drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), road);
      canvas.drawLine(Offset(size.width * f, 0), Offset(size.width * f, size.height), road);
    }
    if (points.length < 2) return;
 
    // Lintang/bujur → x/y. Bujur dikali cos(lintang) agar bentuk jalur tidak gepeng,
    // lintang dibalik karena utara (lintang besar) harus di atas.
    final cos = math.cos(points.first.lat * math.pi / 180);
    final xs = points.map((p) => p.lng * cos).toList();
    final ys = points.map((p) => -p.lat).toList();
    final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
    final span = math.max(maxX - minX, maxY - minY);
    final pad = size.width * 0.14;
    final scale = span == 0 ? 0.0 : (size.width - 2 * pad) / span;
    final offX = (size.width - (maxX - minX) * scale) / 2, offY = (size.height - (maxY - minY) * scale) / 2;
 
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final o = Offset(offX + (xs[i] - minX) * scale, offY + (ys[i] - minY) * scale);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = RunColors.route
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.055
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }
 
  @override
  bool shouldRepaint(_RoutePainter old) => old.points != points;
}
 
// ================================================================
//  Pace tiap kilometer (batang horizontal)
// ================================================================
class SplitBars extends StatelessWidget {
  final List<RunSplit> splits;
 
  const SplitBars({super.key, required this.splits});
 
  @override
  Widget build(BuildContext context) {
    if (splits.isEmpty) {
      return const Text('Belum sampai 1 km.', style: TextStyle(color: RunColors.muted));
    }
    // Batang terpanjang = km tercepat (pace terkecil)
    final paces = splits.map((s) => s.paceS).toList();
    final fastest = paces.reduce(math.min), slowest = paces.reduce(math.max);
    double widthOf(double pace) {
      if (slowest == fastest) return 0.9;
      return 0.35 + 0.65 * (slowest - pace) / (slowest - fastest);
    }
 
    return Column(
      children: [
        for (final s in splits)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3.5),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(s.isPartial ? formatJarak(s.distanceM) : '${s.km}', style: runNumber(18, weight: FontWeight.w600)),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: widthOf(s.paceS),
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          color: s.isPartial ? RunColors.partial : RunColors.route,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: Text(formatPace(s.paceS), textAlign: TextAlign.right, style: runNumber(18, weight: FontWeight.w600)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
