// [Materi 12] Unit test pelacak lari: RunTracker (jarak, waktu, jeda, split),
// format angka, dan parsing JSON dari server. Tanpa HP / GPS sungguhan:
// titik GPS dan jam dibuat sendiri di sini.
import 'package:flutter_test/flutter_test.dart';
import 'package:login_firebase/models/run.dart';
import 'package:login_firebase/services/run_tracker.dart';
 
/// Jam palsu yang bisa dimajukan sesuka hati
class FakeClock {
  DateTime now = DateTime.utc(2026, 12, 22, 6, 15);
  void advance(int seconds) => now = now.add(Duration(seconds: seconds));
}
 
/// 1 meter ke utara ≈ 1/111195 derajat lintang
const double metersPerDegree = 111195;
double latAfter(double meters) => -6.2 + meters / metersPerDegree;
 
void main() {
  group('format', () {
    test('jarak dibulatkan ke bawah, koma desimal', () {
      expect(formatJarak(5029), '5,02');
      expect(formatJarak(0), '0,00');
      expect(formatJarak(999), '0,99');
    });
    test('durasi & pace', () {
      expect(formatDurasi(1752), '29:12');
      expect(formatDurasi(3723), '1:02:03');
      expect(formatPace(349.4), '5:49');
      expect(formatPace(null), '–');
      expect(formatPace(double.infinity), '–');
    });
    test('tanggal', () {
      final now = DateTime(2026, 12, 28);
      expect(formatTanggalLari(DateTime(2026, 12, 22, 6), now: now), 'Selasa, 22 Des');
      expect(formatTanggalLari(DateTime(2025, 1, 5), now: now), 'Minggu, 5 Jan 2025');
    });
  });
 
  test('Haversine: 0,001° lintang ≈ 111 meter', () {
    expect(RunTracker.distanceBetween(-6.2, 106.8, -6.201, 106.8), closeTo(111.2, 0.2));
  });
 
  group('RunTracker', () {
    late FakeClock clock;
    late RunTracker t;
 
    setUp(() {
      clock = FakeClock();
      t = RunTracker(clock: () => clock.now);
    });
 
    /// Lari ke utara: tiap [stepS] detik maju [stepM] meter, sebanyak [n] kali
    void runNorth(double fromM, int n, {double stepM = 10, int stepS = 3}) {
      for (var i = 1; i <= n; i++) {
        clock.advance(stepS);
        t.addPosition(latAfter(fromM + i * stepM), 106.8, accuracy: 5);
      }
    }
 
    test('titik sebelum Start diabaikan', () {
      expect(t.addPosition(-6.2, 106.8), isFalse);
      expect(t.status, RunStatus.siap);
    });
 
    test('jarak, waktu, pace rata-rata', () {
      t.start();
      t.addPosition(latAfter(0), 106.8, accuracy: 5);
      runNorth(0, 101); // 1010 m dalam 303 detik (5:00 /km)
      expect(t.distanceM, closeTo(1010, 1));
      expect(t.elapsedS, 303);
      expect(t.avgPaceS, closeTo(300, 1)); // 5:00 /km
      expect(t.currentPaceS, closeTo(300, 5));
      expect(t.completedSplits.length, 1);
      expect(t.completedSplits.first.durationS, closeTo(300, 1));
      expect(t.kmMarkers.length, 1);
    });
 
    test('jeda: waktu berhenti & jarak selama jeda tidak dihitung', () {
      t.start();
      t.addPosition(latAfter(0), 106.8, accuracy: 5);
      runNorth(0, 10); // 100 m, 30 detik
      t.pause();
      clock.advance(120); // istirahat 2 menit
      expect(t.addPosition(latAfter(500), 106.8, accuracy: 5), isFalse);
      expect(t.elapsedS, 30);
      expect(t.currentPaceS, isNull);
      t.resume();
      t.addPosition(latAfter(300), 106.8, accuracy: 5); // titik pertama setelah jeda: jarak 0
      runNorth(300, 10);
      expect(t.distanceM, closeTo(200, 1));
      expect(t.elapsedS, 60);
    });
 
    test('penyaring GPS: akurasi buruk, lompatan, dan getaran saat diam', () {
      t.start();
      t.addPosition(latAfter(0), 106.8, accuracy: 5);
      clock.advance(3);
      expect(t.addPosition(latAfter(10), 106.8, accuracy: 60), isFalse, reason: 'akurasi 60 m');
      expect(t.addPosition(latAfter(1), 106.8, accuracy: 5), isFalse, reason: 'baru bergeser 1 m');
      expect(t.addPosition(latAfter(200), 106.8, accuracy: 5), isFalse, reason: '200 m dalam 3 detik');
      expect(t.addPosition(latAfter(12), 106.8, accuracy: 5), isTrue);
      expect(t.distanceM, closeTo(12, 0.5));
    });
 
    test('split: km terakhir yang belum penuh ikut di ringkasan', () {
      t.start();
      t.addPosition(latAfter(0), 106.8, accuracy: 5);
      runNorth(0, 100); // km 1: 300 detik
      runNorth(1000, 100, stepS: 4); // km 2: 400 detik
      runNorth(2000, 30, stepS: 4); // 300 m: 120 detik
      // (1000 m dari Haversine bisa 999,99 m → split km 1 baru tercatat di titik berikutnya;
      //  waktunya tetap tepat berkat interpolasi)
      t.finish();
      final s = t.allSplits;
      expect(s.map((x) => x.km), [1, 2, 3]);
      expect(s[0].durationS, closeTo(300, 1));
      expect(s[1].durationS, closeTo(400, 1));
      expect(s[2].isPartial, isTrue);
      expect(s[2].distanceM, closeTo(300, 1));
      expect(s[2].paceS, closeTo(400, 5));
      expect(RunTracker.kmMarkersOf(t.points).length, 2);
    });
 
    test('finish → lanjut lari → finish lagi', () {
      t.start();
      t.addPosition(latAfter(0), 106.8, accuracy: 5);
      runNorth(0, 5);
      t.finish();
      clock.advance(60);
      expect(t.elapsedS, 15, reason: 'jam berhenti di ringkasan');
      t.resume();
      runNorth(50, 5);
      t.finish();
      expect(t.elapsedS, 30);
      expect(t.distanceM, closeTo(90, 1), reason: 'titik pertama setelah lanjut tidak menambah jarak');
    });
 
    test('toNewRun → JSON untuk POST /api/me/runs', () {
      t.start();
      t.addPosition(latAfter(0), 106.8, accuracy: 5);
      runNorth(0, 20);
      t.finish();
      expect(t.canSave, isTrue);
      final json = t.toNewRun(clientId: 'uid-1', startLabel: 'Jl. Anggrek').toJson();
      expect(json['client_id'], 'uid-1');
      expect(json['started_at'], '2026-12-22T06:15:00.000Z');
      expect(json['distance_m'], 200);
      expect(json['duration_s'], 60);
      expect((json['points'] as List).length, 21);
      expect((json['points'] as List)[1], [closeTo(-6.19991, 1e-5), 106.8, 3]);
      expect((json['splits'] as List).single, {'km': 1, 'distance_m': 200, 'duration_s': 60});
    });
 
    test('lari tanpa gerak tidak bisa disimpan', () {
      t.start();
      t.addPosition(latAfter(0), 106.8, accuracy: 5);
      t.finish();
      expect(t.canSave, isFalse);
    });
  });
 
  test('RunDetail.fromJson (respons GET /api/me/runs/{id})', () {
    final d = RunDetail.fromJson({
      'id': 7,
      'client_id': 'uid-1',
      'started_at': '2026-12-21T23:15:00Z',
      'finished_at': '2026-12-21T23:45:00Z',
      'distance_m': 5020,
      'duration_s': 1752,
      'avg_pace_s': 349,
      'start_label': 'Jl. Anggrek',
      'splits': [
        {'km': 1, 'distance_m': 1000, 'duration_s': 352},
        {'km': 6, 'distance_m': 20, 'duration_s': 7},
      ],
      'preview': [
        [-6.2, 106.8],
        [-6.21, 106.81],
      ],
      'points': [
        [-6.2, 106.8, 0],
        [-6.2001, 106.8, 3],
      ],
    });
    expect(d.startedAt.isUtc, isFalse, reason: 'diubah ke jam HP');
    expect(d.startedAt, DateTime.utc(2026, 12, 21, 23, 15).toLocal());
    expect(d.avgPaceS, 349);
    expect(d.splits.last.isPartial, isTrue);
    expect(d.preview.length, 2);
    expect(d.points[1].elapsedS, 3);
  });
}
