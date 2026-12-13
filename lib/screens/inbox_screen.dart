import 'package:flutter/material.dart';
import 'package:login_firebase/models/app_notification.dart';
import 'package:login_firebase/services/api_service.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  late Future<List<AppNotification>> _notificationsFuture;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _notificationsFuture = ApiService.getNotifications();
    });
  }

  Future<void> _markAllRead() async {
    final ok = await ApiService.markAllAsRead();
    if (!mounted) return;
    if (ok) {
      _refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Semua notifikasi ditandai dibaca')),
      );
    }
  }

  Future<void> _openDetail(AppNotification item) async {
    if (!item.isRead) {
      await ApiService.markAsRead(item.id);
    }

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(item.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.imageUrl != null && item.imageUrl!.isNotEmpty) ...[
              Image.network(item.imageUrl!, fit: BoxFit.cover),
              const SizedBox(height: 12),
            ],
            Text(item.body),
            const SizedBox(height: 12),
            Text(
              item.createdAt,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );

    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kotak Masuk Notifikasi'),
        actions: [
          IconButton(
            tooltip: 'Tandai semua dibaca',
            icon: const Icon(Icons.done_all),
            onPressed: _markAllRead,
          ),
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
        ],
      ),
      body: FutureBuilder<List<AppNotification>>(
        future: _notificationsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('Belum ada notifikasi dari server.'));
          }

          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final notif = items[index];
                return ListTile(
                  leading: Icon(
                    notif.isRead
                        ? Icons.mark_email_read_outlined
                        : Icons.mark_email_unread,
                    color: notif.isRead ? Colors.grey : Colors.blue,
                  ),
                  title: Text(
                    notif.title,
                    style: TextStyle(
                      fontWeight: notif.isRead ? FontWeight.normal : FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    notif.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Text(
                    notif.isRead ? 'Dibaca' : 'Baru',
                    style: TextStyle(
                      fontSize: 12,
                      color: notif.isRead ? Colors.grey : Colors.blue,
                    ),
                  ),
                  onTap: () => _openDetail(notif),
                );
              },
            ),
          );
        },
      ),
    );
  }
}