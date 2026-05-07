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

  String status = "IDLE";
  double weight = 0;
  double distance = 0;

  @override
  void initState() {
    super.initState();
    listenData();
    setupFCM();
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
      }
    });

    // when user taps a notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      final notif = message.notification;
      if (notif != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(notif.title ?? 'Notification opened')),
        );
      }
    });
  }

  // 📡 LIVE FIRESTORE LISTENER
  void listenData() {
    db.collection("smartbin").doc("status").snapshots().listen((doc) {
      if (doc.exists) {
        final data = doc.data();

        setState(() {
          status = data?["status"] ?? "IDLE";
          weight = (data?["weight"] ?? 0).toDouble();
          distance = (data?["distance"] ?? 0).toDouble();
        });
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,

      appBar: AppBar(
        title: const Text("SmartBin Dashboard"),
        backgroundColor: Colors.green,
        centerTitle: true,
      ),

      // 🎨 UI DASHBOARD
      body: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [

            const Text(
              "SMART BIN SYSTEM",
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),

            const SizedBox(height: 40),

            // STATUS CARD
            Card(
              color: Colors.green[700],
              child: ListTile(
                leading: const Icon(Icons.info, color: Colors.white),
                title: const Text("STATUS",
                    style: TextStyle(color: Colors.white)),
                subtitle: Text(
                  status,
                  style: const TextStyle(color: Colors.white, fontSize: 20),
                ),
              ),
            ),

            const SizedBox(height: 15),

            // WEIGHT CARD
            Card(
              color: Colors.blue[700],
              child: ListTile(
                leading: const Icon(Icons.scale, color: Colors.white),
                title: const Text("WEIGHT",
                    style: TextStyle(color: Colors.white)),
                subtitle: Text(
                  "${weight.toStringAsFixed(2)} kg",
                  style: const TextStyle(color: Colors.white, fontSize: 20),
                ),
              ),
            ),

            const SizedBox(height: 15),

            // DISTANCE CARD
            Card(
              color: Colors.orange[700],
              child: ListTile(
                leading: const Icon(Icons.height, color: Colors.white),
                title: const Text("DISTANCE",
                    style: TextStyle(color: Colors.white)),
                subtitle: Text(
                  "${distance.toStringAsFixed(1)} cm",
                  style: const TextStyle(color: Colors.white, fontSize: 20),
                ),
              ),
            ),

            const SizedBox(height: 40),

            // BUTTON
            ElevatedButton.icon(
              onPressed: sendCommand,
              icon: const Icon(Icons.delete),
              label: const Text("Trash Collected"),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 15,
                ),
                textStyle: const TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}