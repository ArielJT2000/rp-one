import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../features/receipts/domain/income_entry.dart';
import '../../features/receipts/domain/receipt_voucher.dart';

/// Notificaciones locales:
/// - Créditos (saldar): 10:00, 3 días previos al vencimiento (1/día).
/// - Cobros (cobrar cliente): 11:00, 3 días previos al vencimiento (1/día).
class DueReminderNotifications {
  DueReminderNotifications._();
  static final DueReminderNotifications instance = DueReminderNotifications._();

  static const _channelId = 'rp_one_due_reminders';
  static const _channelName = 'Recordatorios de vencimiento';
  static const _daysBefore = 3;
  static const _creditHour = 10;
  static const _collectionHour = 11;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;

  Future<void> initialize() async {
    if (_ready) return;
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Tegucigalpa'));
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: ios),
    );
    await _requestPermission();
    _ready = true;
  }

  Future<void> _requestPermission() async {
    if (kIsWeb) return;
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'Avisos de créditos y cobros por vencer',
          importance: Importance.high,
        ),
      );
    } else if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      await ios?.requestPermissions(alert: true, badge: true, sound: true);
    }
  }

  /// Programa avisos D-3, D-2 y D-1 a las 10:00 para un crédito.
  Future<void> scheduleCredit(ReceiptVoucher voucher) async {
    await initialize();
    await cancelCredit(voucher.id);
    if (!voucher.isOpenPayable || voucher.dueDate == null) return;

    final due = _dateOnly(voucher.dueDate!);
    final dateLabel = DateFormat('dd/MM/yyyy').format(due);
    final supplier = voucher.supplierName.trim().isEmpty
        ? 'proveedor'
        : voucher.supplierName.trim();

    for (var daysBefore = _daysBefore; daysBefore >= 1; daysBefore--) {
      final day = due.subtract(Duration(days: daysBefore));
      final when = _atLocal(day, _creditHour);
      if (!when.isAfter(tz.TZDateTime.now(tz.local))) continue;

      final id = _notifId(kind: 1, entityId: voucher.id, daysBefore: daysBefore);
      final body = daysBefore == 1
          ? 'Tiene un crédito por pagar a $supplier que se vence mañana ($dateLabel). Saldar crédito.'
          : 'Tiene un crédito por pagar a $supplier que se vencerá el $dateLabel (faltan $daysBefore días). Saldar crédito.';

      await _plugin.zonedSchedule(
        id: id,
        title: 'Recordatorio · Crédito',
        body: body,
        scheduledDate: when,
        notificationDetails: _details(),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: 'credit:${voucher.id}',
      );
    }
  }

  /// Programa avisos D-3, D-2 y D-1 a las 11:00 para un cobro pendiente.
  Future<void> scheduleCollection(IncomeEntry entry) async {
    await initialize();
    await cancelCollection(entry.id);
    if (!entry.isOpenPending || entry.dueDate == null) return;

    final due = _dateOnly(entry.dueDate!);
    final dateLabel = DateFormat('dd/MM/yyyy').format(due);
    final client =
        entry.cliente.trim().isEmpty ? 'cliente' : entry.cliente.trim();

    for (var daysBefore = _daysBefore; daysBefore >= 1; daysBefore--) {
      final day = due.subtract(Duration(days: daysBefore));
      final when = _atLocal(day, _collectionHour);
      if (!when.isAfter(tz.TZDateTime.now(tz.local))) continue;

      final id = _notifId(kind: 2, entityId: entry.id, daysBefore: daysBefore);
      final body = daysBefore == 1
          ? 'Recordatorio a cobrar a $client: el cobro se vence mañana ($dateLabel). Saldar cobros.'
          : 'Recordatorio a cobrar a $client: el cobro se vencerá el $dateLabel (faltan $daysBefore días). Saldar cobros.';

      await _plugin.zonedSchedule(
        id: id,
        title: 'Recordatorio · Cobro',
        body: body,
        scheduledDate: when,
        notificationDetails: _details(),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: 'collection:${entry.id}',
      );
    }
  }

  Future<void> cancelAllScheduled() async {
    await initialize();
    await _plugin.cancelAll();
  }

  Future<void> cancelCredit(String receiptId) async {
    await initialize();
    for (var d = 1; d <= _daysBefore; d++) {
      await _plugin.cancel(
        id: _notifId(kind: 1, entityId: receiptId, daysBefore: d),
      );
    }
  }

  Future<void> cancelCollection(String incomeId) async {
    await initialize();
    for (var d = 1; d <= _daysBefore; d++) {
      await _plugin.cancel(
        id: _notifId(kind: 2, entityId: incomeId, daysBefore: d),
      );
    }
  }

  NotificationDetails _details() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Avisos de créditos y cobros por vencer',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  tz.TZDateTime _atLocal(DateTime day, int hour) {
    return tz.TZDateTime(tz.local, day.year, day.month, day.day, hour);
  }

  /// ID estable 32-bit a partir de tipo + entidad + día previo.
  int _notifId({
    required int kind,
    required String entityId,
    required int daysBefore,
  }) {
    final h = Object.hash(kind, entityId, daysBefore);
    return h & 0x7fffffff;
  }
}
