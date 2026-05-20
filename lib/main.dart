import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'services/notification_service.dart';
import 'firebase_options.dart';

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // init local notifications
  await NotificationService().init();

  // background message handler
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  runApp(const SmartBinApp());
}

class SmartBinApp extends StatelessWidget {
  const SmartBinApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SmartBinHome(),
    );
  }
}

class SmartBinHome extends StatefulWidget {
  const SmartBinHome({super.key});

  @override
  State<SmartBinHome> createState() => _SmartBinHomeState();
}

class _SmartBinHomeState extends State<SmartBinHome> {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  int _selectedIndex = 0;

  late final Stream<QuerySnapshot> _notificationsStream;

  String status = "IDLE";
  double weight = 0;
  double distance = 0;
  String _prevStatus = "";
  String displayStatus = "Collecting Trash";

  @override
  void initState() {
    super.initState();
    listenData();
    setupFCM();
    _notificationsStream = db.collection('notifications').orderBy('timestamp', descending: true).snapshots();
  }

  void setupFCM() async {
    final messaging = FirebaseMessaging.instance;

    // request permission (iOS)
    await messaging.requestPermission(alert: true, badge: true, sound: true);

    // get token (useful for debugging / server)
    final token = await messaging.getToken();
    if (token != null) {
      // print to console; consider sending to your server
      // ignore: avoid_print
      print('FCM token: $token');
    }

    // subscribe to a topic so the Pi can publish to this topic
    try {
      await FirebaseMessaging.instance.subscribeToTopic('smartbin_pickup');
      // ignore: avoid_print
      print('Subscribed to topic: smartbin_pickup');
    } catch (e) {
      // ignore: avoid_print
      print('Topic subscription failed: $e');
    }

    // foreground messages -> show local notification
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notif = message.notification;
      if (notif != null) {
        NotificationService().showNotification(
          id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          title: notif.title ?? 'SmartBin',
          body: notif.body ?? 'Bin needs pickup',
        );
        // persist to history
        _addNotificationToHistory(notif.title ?? 'SmartBin', notif.body ?? 'Bin needs pickup');
      }
    });

    // when user taps a notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      final notif = message.notification;
      if (notif != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(notif.title ?? 'Notification opened')),
        );
        _addNotificationToHistory(notif.title ?? 'SmartBin', notif.body ?? 'Opened notification');
      }
    });
  }

  // add a notification entry to Firestore history
  void _addNotificationToHistory(String title, String body) {
    try {
      db.collection('notifications').add({
        'title': title,
        'body': body,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      // ignore errors here
    }
  }

  // 📡 LIVE FIRESTORE LISTENER
  void listenData() {
    db.collection("smartbin").doc("status").snapshots().listen((doc) {
      if (doc.exists) {
        final data = doc.data();

        final oldStatus = status;

        setState(() {
          status = data?["status"] ?? "IDLE";
          weight = (data?["weight"] ?? 0).toDouble();
          distance = (data?["distance"] ?? 0).toDouble();

          // map raw status to friendly label
          if (status == "IDLE") {
            displayStatus = "Collecting Trash";
          } else if (status == "STOP_OBSTACLE") {
            displayStatus = "Stopping — obstacle in front";
          } else if (status == "ACTIVE") {
            displayStatus = "Moving";
          } else if (status == "RETURNING") {
            displayStatus = "Returning";
          } else {
            displayStatus = status;
          }
        });

        // react to status transitions
        final newStatus = status;
        if (newStatus != oldStatus) {
          // obstacle stop -> show notification
          if (newStatus == "STOP_OBSTACLE") {
            NotificationService().showNotification(
              id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
              title: 'Robot stopped',
              body: 'Robot stopped due to obstacle',
            );
          }

          // started moving -> show ETA if provided
          if (newStatus == "ACTIVE") {
            final eta = data?["eta_seconds"];
            String body = 'Robot started moving';
            if (eta != null) {
              body = 'Robot started moving — ETA: ${eta}s';
            }
            NotificationService().showNotification(
              id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
              title: 'Robot moving',
              body: body,
            );
          }
        }
      }
    });
  }

  // 📤 SEND COMMAND TO FIREBASE
  void sendCommand() {
    db.collection("smartbin").doc("command").set({
      "action": "TRASH_COLLECTED",
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Command Sent ✔")),
    );
  }

  // confirm then clear notifications history
  Future<void> _confirmClear() async {
    final doClear = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear history?'),
        content: const Text('This will permanently delete all notification history.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Clear', style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (doClear == true) {
      await _clearHistory();
    }
  }

  Future<void> _clearHistory() async {
    try {
      final col = db.collection('notifications');
      final snapshot = await col.get();
      if (snapshot.docs.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No history to clear')));
        return;
      }

      final batch = db.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('History cleared')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to clear history')));
    }
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFF0B1326);
    const primary = Color(0xFF4EDEA3);
    const primaryContainer = Color(0xFF10B981);

    // determine status color mapping
    Color getStatusColor(String s) {
      switch (s) {
        case 'IDLE':
          return Colors.orangeAccent;
        case 'ACTIVE':
          return Colors.blueAccent;
        case 'STOP_OBSTACLE':
          return Colors.redAccent;
        case 'RETURNING':
          return Colors.blueAccent;
        case 'READY':
        case 'TRASH_READY':
          return Colors.greenAccent;
        default:
          return primary;
      }
    }

    final statusColor = getStatusColor(status);

    Widget metricCard(IconData icon, String label, String value, String unit, Color tint) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.03),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.04)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: tint, size: 22),
                Text(label, style: const TextStyle(color: Color(0xFFBBCABF), fontSize: 12)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(value, style: const TextStyle(color: Color(0xFFDAE2FD), fontSize: 36, fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                Text(unit, style: const TextStyle(color: Color(0xFF86948A), fontSize: 12)),
              ],
            ),
          ],
        ),
      );
    }

    Widget homeContent() {
      return SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 160),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top bar: sensor icon + label
                  Row(
                    children: [
                      Icon(Icons.sensors, color: primary, size: 28),
                      const SizedBox(width: 8),
                      Text('SmartBin-x', style: const TextStyle(color: primary, fontSize: 20, fontWeight: FontWeight.w600)),
                    ],
                  ),

                  const SizedBox(height: 28),

                  // Hero status
                  Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 220,
                          height: 220,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withOpacity(0.03),
                            border: Border.all(color: statusColor.withOpacity(0.18), width: 2),
                            boxShadow: [BoxShadow(color: statusColor.withOpacity(0.12), blurRadius: 40, spreadRadius: 8)],
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle, color: statusColor, size: 52),
                            const SizedBox(height: 6),
                            const Text('STATUS', style: TextStyle(color: Color(0xFFBBCABF), fontSize: 12, letterSpacing: 2)),
                            const SizedBox(height: 6),
                                            Text(displayStatus.toUpperCase(), style: const TextStyle(color: primary, fontSize: 20, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Metric cards
                  Row(
                    children: [
                      Expanded(child: metricCard(Icons.scale, 'WEIGHT', weight.toStringAsFixed(2), 'kg', Colors.blueAccent)),
                      const SizedBox(width: 12),
                      Expanded(child: metricCard(Icons.straighten, 'DISTANCE', distance.toStringAsFixed(1), 'cm', Colors.orangeAccent)),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Connectivity image / decoration
                  Container(
                    height: 160,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: Colors.white.withOpacity(0.02),
                    ),
                    clipBehavior: Clip.hardEdge,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          'https://lh3.googleusercontent.com/aida-public/AB6AXuAMvzxEoJvz-5PF5b5N_V33ydWI_w5N-jgnT_6x4PZZk63tccWMO89_rV6cE7fGQnKBrJck29Oau6XCZi5MhRGsXgU-07mHRDBEBQvyp3JwRnNILfyNbXWA3K6uHCzoUx6lyfl274Or2Q34-bBJVpUQh1NtChTXmkn4hp8iC8xP6CdHjAhh8gVjd8F0HNh3ObkfgDdB8xnygpFtgEp_1Ow0gWal1opjxuuO1rlsyiP8rgXiRLMHUZg7EqcMdE3Fcdbj7h2EMtPVGh4',
                          fit: BoxFit.cover,
                          color: Colors.white.withOpacity(0.06),
                          colorBlendMode: BlendMode.modulate,
                        ),
                        Container(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [bgColor.withOpacity(0.6), Colors.transparent]))),
                        Positioned(bottom: 12, left: 12, child: Row(children: [Container(width:8,height:8,decoration: BoxDecoration(color: primary,borderRadius: BorderRadius.circular(8)),), const SizedBox(width:8), Text('LIVE DATA STREAMING', style: const TextStyle(color: primary))])),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Bottom action button
            Positioned(
              left: 20,
              right: 20,
              bottom: 28,
              child: ElevatedButton.icon(
                onPressed: sendCommand,
                icon: const Icon(Icons.delete_sweep),
                label: const Text('Trash Collected', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryContainer,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget historyContent() {
      return SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('History', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                  ElevatedButton.icon(
                    onPressed: _confirmClear,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Clear History'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _notificationsStream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) return Center(child: Text('Error loading history', style: TextStyle(color: Colors.white)));
                  if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) return Center(child: Text('No notifications yet', style: TextStyle(color: Colors.white70)));

                  return ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const Divider(height: 12),
                    itemBuilder: (context, index) {
                      final d = docs[index];
                      final title = d['title'] ?? 'Notification';
                      final body = d['body'] ?? '';
                      final ts = d['timestamp'];
                      final timeText = ts is Timestamp ? ts.toDate().toLocal().toString() : (ts?.toString() ?? '');

                      return ListTile(
                        leading: Icon(Icons.notifications, color: Colors.white70),
                        title: Text(title, style: const TextStyle(color: Colors.white)),
                        subtitle: Text(body, style: const TextStyle(color: Colors.white70)),
                        trailing: Text(timeText, style: const TextStyle(fontSize: 11, color: Colors.white60)),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: bgColor,
      body: IndexedStack(
        index: _selectedIndex,
        children: [homeContent(), historyContent()],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (i) => setState(() => _selectedIndex = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
        ],
      ),
    );
  }
}