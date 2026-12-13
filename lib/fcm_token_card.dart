import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Kartu untuk menampilkan FCM Token, tombol salin,
/// serta tombol Subscribe / Unsubscribe topic "kelas".
class FcmTokenCard extends StatefulWidget {
  const FcmTokenCard({super.key});

  @override
  State<FcmTokenCard> createState() => _FcmTokenCardState();
}

class _FcmTokenCardState extends State<FcmTokenCard> {
  // Default true karena NotificationService.init() langsung subscribe ke 'kelas'
  bool _isSubscribed = true;
  bool _isLoadingTopic = false;

  Future<void> _toggleTopic() async {
    setState(() => _isLoadingTopic = true);
    try {
      if (_isSubscribed) {
        await FirebaseMessaging.instance.unsubscribeFromTopic('kelas');
      } else {
        await FirebaseMessaging.instance.subscribeToTopic('kelas');
      }
      setState(() => _isSubscribed = !_isSubscribed);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isSubscribed
                ? 'Berhasil Subscribe ke topic "kelas"'
                : 'Berhasil Unsubscribe dari topic "kelas"',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengubah status topic: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoadingTopic = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      // ignore: deprecated_member_use
      future: FirebaseMessaging.instance.getToken(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final token = snapshot.data ?? 'Token tidak tersedia';

        return Card(
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'FCM Token:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  token,
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Salin Token'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: token));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Token disalin!')),
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: Icon(
                          _isSubscribed
                              ? Icons.notifications_off
                              : Icons.notifications_active,
                          size: 18,
                        ),
                        label: Text(
                          _isLoadingTopic
                              ? 'Memproses...'
                              : (_isSubscribed
                                  ? 'Unsubscribe Kelas'
                                  : 'Subscribe Kelas'),
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: _isLoadingTopic ? null : _toggleTopic,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}