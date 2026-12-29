import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:login_firebase/firebase_options.dart';
import 'package:login_firebase/notification_service.dart';
import 'package:login_firebase/fcm_token_card.dart';
import 'package:login_firebase/models/run.dart';
import 'package:login_firebase/screens/chat_list_screen.dart';
import 'package:login_firebase/screens/inbox_screen.dart';
import 'package:login_firebase/screens/profile_screen.dart';
import 'package:login_firebase/screens/run_history_screen.dart';
import 'package:login_firebase/screens/run_screen.dart';
import 'package:login_firebase/services/api_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Daftarkan handler untuk pesan saat aplikasi background / mati
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  runApp(const MyApp());

  // Inisialisasi notifikasi (izin, token, listener)
  await NotificationService.init();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Firebase Auth Simple',
      navigatorKey: navigatorKey, // agar bisa navigasi dari notifikasi
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData && snapshot.data != null) {
          return UserInfoScreen(user: snapshot.data!);
        }
        return const LoginScreen();
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLogin = true;
  bool _isLoading = false;

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email dan password wajib diisi')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      if (_isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Autentikasi gagal')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isLogin ? 'Login Firebase' : 'Register Firebase'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.lock_person, size: 80, color: Colors.blue),
              const SizedBox(height: 16),
              Text(
                _isLogin ? 'Silakan Login' : 'Buat Akun Baru',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submit,
                  child: _isLoading
                      ? const CircularProgressIndicator()
                      : Text(_isLogin ? 'Login' : 'Daftar'),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => setState(() => _isLogin = !_isLogin),
                child: Text(
                  _isLogin
                      ? 'Belum punya akun? Daftar di sini'
                      : 'Sudah punya akun? Login di sini',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class UserInfoScreen extends StatefulWidget {
  final User user;

  const UserInfoScreen({super.key, required this.user});

  @override
  State<UserInfoScreen> createState() => _UserInfoScreenState();
}

class _UserInfoScreenState extends State<UserInfoScreen> {
  int _unread = 0;
  int _chatUnread = 0;
  RunTotals? _runTotals;
  StreamSubscription? _messageSub;

  @override
  void initState() {
    super.initState();
    _syncUserAndDevice();
    _messageSub = NotificationService.onForegroundMessage.listen((_) {
      _loadUnread();
    });
  }

  @override
  void dispose() {
    _messageSub?.cancel();
    super.dispose();
  }

  Future<void> _syncUserAndDevice() async {
    try {
      // 1. Panggil POST /api/me/login lebih dulu agar user terdaftar di MySQL
      await ApiService.loginAndSync();

      // 2. Daftarkan FCM Token perangkat ke MySQL
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await ApiService.registerDevice(
          fcmToken: token,
          platform: 'android',
          deviceName: 'Android Device',
        );
      }

      // 3. Muat jumlah notifikasi, chat belum dibaca, dan ringkasan lari
      await _loadUnread();
    } catch (e) {
      debugPrint('Gagal sinkronisasi ke backend: $e');
    }
  }

  Future<void> _loadUnread() async {
    try {
      final notifs = await ApiService.getNotifications(onlyUnread: true);
      if (mounted) setState(() => _unread = notifs.length);
    } catch (e) {
      debugPrint('[API] Gagal memuat jumlah notifikasi belum dibaca: $e');
    }

    try {
      final chats = await ApiService.getChats();
      if (mounted) setState(() => _chatUnread = chats.totalUnread);
    } on ApiException catch (e) {
      debugPrint('[API] Gagal memuat jumlah chat belum dibaca: $e');
    }

    try {
      final runs = await ApiService.getRuns(limit: 1);
      if (mounted) setState(() => _runTotals = runs.totals);
    } on ApiException catch (e) {
      debugPrint('[API] Gagal memuat ringkasan lari: $e');
    }
  }

  Future<void> _openInbox() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const InboxScreen()),
    );
    _loadUnread();
  }

  Future<void> _openChats() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ChatListScreen()),
    );
    _loadUnread();
  }

  Future<void> _openRun() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RunScreen()),
    );
    _loadUnread();
  }

  Future<void> _openRunHistory() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RunHistoryScreen()),
    );
    _loadUnread();
  }

  Future<void> _logout() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await ApiService.unregisterDevice(token);
      }
    } catch (_) {
      // Tetap lanjutkan logout meskipun server lokal sedang mati
    }
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard User'),
        actions: [
          IconButton(
            tooltip: 'Chat',
            onPressed: _openChats,
            icon: Badge(
              isLabelVisible: _chatUnread > 0,
              label: Text('$_chatUnread'),
              child: const Icon(Icons.chat),
            ),
          ),
          IconButton(
            tooltip: 'Kotak Masuk',
            onPressed: _openInbox,
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              child: const Icon(Icons.notifications),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _logout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              const Icon(
                Icons.verified_user,
                size: 80,
                color: Colors.green,
              ),
              const SizedBox(height: 16),
              const Text(
                'Login Berhasil!',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Card(
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.email),
                        title: const Text('Email'),
                        subtitle: Text(widget.user.email ?? '-'),
                      ),
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.fingerprint),
                        title: const Text('User ID (UID)'),
                        subtitle: Text(widget.user.uid),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                elevation: 2,
                child: ListTile(
                  leading: const Icon(Icons.chat, color: Color(0xFF075E54)),
                  title: const Text('Chat'),
                  subtitle: Text(
                    _chatUnread > 0
                        ? '$_chatUnread pesan belum dibaca'
                        : 'Kirim pesan ke teman & dosen',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _openChats,
                ),
              ),
              const SizedBox(height: 12),
              Card(
                elevation: 2,
                child: ListTile(
                  leading: Icon(
                    Icons.directions_run,
                    color: Colors.deepOrange.shade700,
                  ),
                  title: const Text('Lari'),
                  subtitle: Text(
                    (_runTotals?.totalRuns ?? 0) > 0
                        ? 'Total ${formatJarak(_runTotals!.totalDistanceM)} km • ${_runTotals!.totalRuns} lari'
                        : 'Lacak jarak, waktu & pace lari Anda',
                  ),
                  trailing: TextButton(
                    onPressed: _openRunHistory,
                    child: const Text('Riwayat'),
                  ),
                  onTap: _openRun,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _openInbox,
                      icon: const Icon(Icons.notifications),
                      label: Text(
                        _unread > 0 ? 'Kotak Masuk ($_unread)' : 'Kotak Masuk',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ProfileScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.person),
                      label: const Text('Profil'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const FcmTokenCard(),
            ],
          ),
        ),
      ),
    );
  }
}
