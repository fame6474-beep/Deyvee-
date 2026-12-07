import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../firebase_options.dart';
import '../models/models.dart';

class FirebaseService {
  bool _initialized = false;
  bool get isConnected => _initialized;

  String? fcmToken;
  String statusMessage =
      'Network Online • Ready for Firebase Instant Sync (Add keys in firebase_options.dart)';

  FirebaseFirestore? get _db =>
      _initialized ? FirebaseFirestore.instance : null;
  FirebaseAuth? get _auth => _initialized ? FirebaseAuth.instance : null;

  Future<void> init({
    void Function(String title, String body)? onForegroundMessage,
  }) async {
    if (!DefaultFirebaseOptions.isConfigured) {
      _initialized = false;
      statusMessage =
          'Online Mandatory Mode (Add Firebase keys in firebase_options.dart for live multi-device Firestore sync)';
      return;
    }

    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      _initialized = true;
      statusMessage = 'Connected • Firebase Real-Time Instant Sync Active';

      // Initialize Firebase Cloud Messaging (FCM)
      try {
        final messaging = FirebaseMessaging.instance;
        await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        if (!kIsWeb) {
          fcmToken = await messaging.getToken();
        }
        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          final title = message.notification?.title ?? 'Deyvee Hotel Restaurant Alert';
          final body = message.notification?.body ?? '';
          if (onForegroundMessage != null) {
            onForegroundMessage(title, body);
          }
        });
      } catch (e) {
        debugPrint('FCM setup skipped: $e');
      }
    } catch (e) {
      _initialized = false;
      statusMessage = 'Firebase connection error: $e';
      debugPrint('Firebase init error: $e');
    }
  }

  Stream<List<Product>>? productsStream() {
    if (_db == null) return null;
    return _db!.collection('products').snapshots().map((snap) {
      return snap.docs.map((d) => Product.fromMap(d.data())).toList();
    });
  }

  Stream<List<KOTTicket>>? kotsStream() {
    if (_db == null) return null;
    return _db!
        .collection('kots')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) {
      return snap.docs.map((d) => KOTTicket.fromMap(d.data())).toList();
    });
  }

  Future<void> seedProductsIfEmpty(List<Product> defaults) async {
    if (_db == null) return;
    final snap = await _db!.collection('products').limit(1).get();
    if (snap.docs.isEmpty) {
      final batch = _db!.batch();
      for (final p in defaults) {
        batch.set(_db!.collection('products').doc(p.id), p.toMap());
      }
      await batch.commit();
    }
  }

  Future<void> syncCheckout({
    required BillOrder order,
    required List<KOTTicket> kots,
    required List<Product> updatedProducts,
  }) async {
    if (_db == null) throw Exception('Firebase not connected');
    final batch = _db!.batch();

    batch.set(
      _db!.collection('orders').doc(order.id),
      order.toMap()..['syncedToFirebase'] = true,
    );

    for (final kot in kots) {
      batch.set(_db!.collection('kots').doc(kot.id), kot.toMap());
    }

    for (final p in updatedProducts) {
      batch.set(
        _db!.collection('products').doc(p.id),
        p.toMap(),
        SetOptions(merge: true),
      );
    }

    await batch.commit();
  }

  Future<void> syncOrder(BillOrder order) async {
    if (_db == null) throw Exception('Firebase not connected');
    await _db!
        .collection('orders')
        .doc(order.id)
        .set(order.toMap()..['syncedToFirebase'] = true, SetOptions(merge: true));
  }

  Future<void> syncRestock(Product product) async {
    if (_db == null) throw Exception('Firebase not connected');
    await _db!
        .collection('products')
        .doc(product.id)
        .set(product.toMap(), SetOptions(merge: true));
  }

  Future<void> syncProduct(Product product) async {
    if (_db == null) throw Exception('Firebase not connected');
    await _db!
        .collection('products')
        .doc(product.id)
        .set(product.toMap(), SetOptions(merge: true));
  }

  Future<void> deleteProduct(String productId) async {
    if (_db == null) throw Exception('Firebase not connected');
    await _db!.collection('products').doc(productId).delete();
  }

  Future<void> syncRestaurantConfig({
    required List<String> tables,
    required List<String> categories,
  }) async {
    if (_db == null) throw Exception('Firebase not connected');
    await _db!.collection('config').doc('restaurant').set({
      'tables': tables,
      'categories': categories,
    }, SetOptions(merge: true));
  }

  Future<void> syncKOTStatus(String kotId, KOTStatus status) async {
    if (_db == null) throw Exception('Firebase not connected');
    await _db!
        .collection('kots')
        .doc(kotId)
        .set({'status': status.name}, SetOptions(merge: true));
  }

  Stream<({int revision, String senderId, Map<String, dynamic> state})?>?
      sharedStateStream() {
    if (_db == null) return null;
    return _db!
        .collection('pos_sync')
        .doc('live_state')
        .snapshots()
        .map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return null;
      final rawJson = data['stateJson'];
      if (rawJson is! String || rawJson.isEmpty) return null;
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return null;
      return (
        revision: (data['revision'] as num?)?.toInt() ?? 0,
        senderId: (data['senderId'] ?? '').toString(),
        state: Map<String, dynamic>.from(decoded),
      );
    });
  }

  Future<void> pushSharedState({
    required Map<String, dynamic> state,
    required int revision,
    required String senderId,
  }) async {
    if (_db == null) return;
    await _db!.collection('pos_sync').doc('live_state').set({
      'revision': revision,
      'senderId': senderId,
      'stateJson': jsonEncode(state),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<bool> submitGuestQrOrder(Map<String, dynamic> qrOrder) async {
    if (_db == null) return false;
    final id = qrOrder['id']?.toString() ?? '';
    if (id.isEmpty) return false;
    await _db!.collection('qr_orders').doc(id).set(qrOrder);
    return true;
  }

  Stream<List<Map<String, dynamic>>>? pendingQrOrdersStream() {
    if (_db == null) return null;
    return _db!
        .collection('qr_orders')
        .where('status', isEqualTo: 'pending_qr')
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  Future<void> ackQrOrder(String qrOrderId) async {
    if (_db == null || qrOrderId.isEmpty) return;
    await _db!
        .collection('qr_orders')
        .doc(qrOrderId)
        .set({'status': 'accepted'}, SetOptions(merge: true));
  }

  Future<User?> signInWithEmail(String email, String password) async {
    if (_auth == null) return null;
    final cred = await _auth!.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    return cred.user;
  }

  Future<void> signOut() async {
    await _auth?.signOut();
  }
}
