import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../../core/services/firebase_bootstrap.dart';
import '../domain/income_entry.dart';
import '../domain/receipt_voucher.dart';

/// Resultado de sincronizar un comprobante (Storage + Google Sheets).
class ReceiptSyncResult {
  const ReceiptSyncResult({
    required this.savedLocally,
    this.attachmentUrl,
    this.sheetTitle,
    this.syncedToSheets = false,
    this.message,
  });

  final bool savedLocally;
  final String? attachmentUrl;
  final String? sheetTitle;
  final bool syncedToSheets;
  final String? message;
}

/// Fecha local YYYY-MM-DD (sin UTC) → pestaña correcta del mes de la factura.
String invoiceDateIsoLocal(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

const _monthNamesEs = [
  'Enero',
  'Febrero',
  'Marzo',
  'Abril',
  'Mayo',
  'Junio',
  'Julio',
  'Agosto',
  'Septiembre',
  'Octubre',
  'Noviembre',
  'Diciembre',
];

/// Ej. "Septiembre 2026 gastos" — misma regla que la Cloud Function.
String sheetTabTitleForInvoice(DateTime invoiceDate, {String kind = 'gastos'}) {
  final month = _monthNamesEs[invoiceDate.month - 1];
  return '$month ${invoiceDate.year} $kind';
}

/// Sube archivo a Storage y llama a `syncReceiptToSheet`.
class ReceiptSyncService {
  ReceiptSyncService({FirebaseStorage? storage, FirebaseFunctions? functions})
    : _storage = storage ?? FirebaseStorage.instance,
      _functions =
          functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseStorage _storage;
  final FirebaseFunctions _functions;

  bool get canSyncRemote =>
      FirebaseBootstrap.current.isConfigured &&
      !FirebaseBootstrap.current.demoMode;

  /// Comprime JPEG para subir más rápido (máx ~1280px / calidad 72).
  Uint8List compressForUpload(Uint8List bytes, {required bool isPdf}) {
    if (isPdf || bytes.lengthInBytes < 180000) return bytes;
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return bytes;
      final resized = decoded.width > 1280
          ? img.copyResize(decoded, width: 1280)
          : decoded;
      final out = Uint8List.fromList(img.encodeJpg(resized, quality: 72));
      return out.lengthInBytes < bytes.lengthInBytes ? out : bytes;
    } catch (_) {
      return bytes;
    }
  }

  Future<String?> uploadAttachment({
    required String companyId,
    required String receiptId,
    required String fileName,
    required Uint8List bytes,
    required bool isPdf,
  }) async {
    if (!canSyncRemote || bytes.isEmpty) return null;

    final payload = compressForUpload(bytes, isPdf: isPdf);
    final safeName = fileName.replaceAll(RegExp(r'[^\w.\-]+'), '_');
    final path = 'companies/$companyId/receipts/$receiptId/$safeName';
    final ref = _storage.ref(path);
    final contentType = isPdf ? 'application/pdf' : 'image/jpeg';

    await ref.putData(
      payload,
      SettableMetadata(
        contentType: contentType,
        cacheControl: 'public,max-age=31536000',
      ),
    );
    return ref.getDownloadURL();
  }

  /// Sincroniza un ingreso a la pestaña "Mes Año ventas".
  /// Si [voided] es true, actualiza la fila existente (ANULADO) aunque montos sean 0.
  Future<ReceiptSyncResult> syncIncomeToGoogleSheets({
    required String receiptId,
    required DateTime invoiceDate,
    required String businessId,
    required String businessName,
    required String cliente,
    required String numeroFactura,
    required String descripcion,
    required int exemptCents,
    required int taxed15Cents,
    required int taxed18Cents,
    required int discountCents,
    required int isvCents,
    required int totalCents,
    String? notes,
    String? attachmentUrl,
    bool voided = false,
  }) async {
    if (!canSyncRemote) {
      return const ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Guardado local. Sheets no configurado (modo demo).',
      );
    }

    try {
      final invoiceIso = invoiceDateIsoLocal(invoiceDate);
      final expectedTab = sheetTabTitleForInvoice(invoiceDate, kind: 'ventas');
      final callable = _functions.httpsCallable(
        'syncIncomeToSheet',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
      );
      final response = await callable.call(<String, dynamic>{
        'receiptId': receiptId,
        'invoiceDate': invoiceIso,
        'businessId': businessId,
        'businessName': businessName,
        'cliente': cliente,
        'numeroFactura': numeroFactura,
        'descripcion': descripcion,
        'valorExento': exemptCents / 100.0,
        'valorGravado15': taxed15Cents / 100.0,
        'valorGravado18': taxed18Cents / 100.0,
        'descuento': discountCents / 100.0,
        'isv15': (taxed15Cents * 0.15).round() / 100.0,
        'isv18': (taxed18Cents * 0.18).round() / 100.0,
        'isv': isvCents / 100.0,
        'total': totalCents / 100.0,
        'notes': notes,
        if (attachmentUrl != null && attachmentUrl.isNotEmpty)
          'attachmentUrl': attachmentUrl,
        if (voided) 'voided': true,
      });

      final data = Map<String, dynamic>.from(response.data as Map);
      final sheetTitle = (data['sheetTitle'] as String?) ?? expectedTab;
      final businessKey = data['businessKey'] as String?;
      final destLabel = switch (businessKey) {
        'pepsi' => 'Pepsi',
        'tortilleria' => 'Tortillería',
        'sigua' => 'Sigua',
        _ => businessName,
      };

      return ReceiptSyncResult(
        savedLocally: true,
        sheetTitle: sheetTitle,
        syncedToSheets: true,
        message: 'Enviado · $destLabel · $sheetTitle',
      );
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint('syncIncomeToSheet error: ${e.code} ${e.message}\n$st');
      return ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Guardado local. Sheets: ${e.message ?? e.code}',
      );
    } catch (e, st) {
      debugPrint('syncIncomeToSheet error: $e\n$st');
      return ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'No se pudo sincronizar Sheets ($e).',
      );
    }
  }

  /// Actualiza Notas en Gastos: Por pagar (naranja) ↔ Saldado (verde).
  /// [remainingLabel] se muestra mientras haya saldo (p. ej. "L 1,500.00").
  Future<ReceiptSyncResult> updatePayableStatusOnSheet({
    required String receiptId,
    required DateTime invoiceDate,
    required String businessId,
    required String businessName,
    required bool settled,
    String? notes,
    String? remainingLabel,
  }) async {
    if (!canSyncRemote) {
      return const ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Estado local actualizado (Sheets no configurado).',
      );
    }
    try {
      final callable = _functions.httpsCallable(
        'updateExpensePayableStatus',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 25)),
      );
      await callable.call(<String, dynamic>{
        'receiptId': receiptId,
        'invoiceDate': invoiceDateIsoLocal(invoiceDate),
        'businessId': businessId,
        'businessName': businessName,
        'status': settled ? 'settled' : 'pending',
        if (notes != null) 'notes': notes,
        if (!settled && remainingLabel != null && remainingLabel.isNotEmpty)
          'remainingLabel': remainingLabel,
      });
      return ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: true,
        message: settled
            ? 'Sheets: Notas → Saldado (verde)'
            : 'Sheets: Notas → Crédito (naranja)',
      );
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint(
        'updateExpensePayableStatus error: ${e.code} ${e.message}\n$st',
      );
      return ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Sheets no actualizó el estado: ${e.message ?? e.code}',
      );
    } catch (e, st) {
      debugPrint('updateExpensePayableStatus error: $e\n$st');
      return ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Sheets no actualizó el estado ($e).',
      );
    }
  }

  /// Actualiza Notas en Ventas: Cobro pendiente (naranja) ↔ Saldado (verde).
  /// [remainingLabel] se muestra mientras haya saldo (p. ej. "L 1,500.00").
  Future<ReceiptSyncResult> updateCollectionStatusOnSheet({
    required String receiptId,
    required DateTime invoiceDate,
    required String businessId,
    required String businessName,
    required bool settled,
    String? notes,
    String? remainingLabel,
  }) async {
    if (!canSyncRemote) {
      return const ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Estado local actualizado (Sheets no configurado).',
      );
    }
    try {
      final callable = _functions.httpsCallable(
        'updateIncomeCollectionStatus',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 25)),
      );
      await callable.call(<String, dynamic>{
        'receiptId': receiptId,
        'invoiceDate': invoiceDateIsoLocal(invoiceDate),
        'businessId': businessId,
        'businessName': businessName,
        'status': settled ? 'settled' : 'pending',
        if (notes != null) 'notes': notes,
        if (!settled && remainingLabel != null && remainingLabel.isNotEmpty)
          'remainingLabel': remainingLabel,
      });
      return ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: true,
        message: settled
            ? 'Sheets: Notas → Saldado (verde)'
            : 'Sheets: Notas → Cobro pendiente (naranja)',
      );
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint(
        'updateIncomeCollectionStatus error: ${e.code} ${e.message}\n$st',
      );
      return ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Sheets no actualizó el estado: ${e.message ?? e.code}',
      );
    } catch (e, st) {
      debugPrint('updateIncomeCollectionStatus error: $e\n$st');
      return ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Sheets no actualizó el estado ($e).',
      );
    }
  }

  /// Sincroniza un gasto al Sheet del negocio según la fecha de la factura.
  Future<ReceiptSyncResult> syncToGoogleSheets({
    required ReceiptVoucher voucher,
    required String companyId,
  }) async {
    if (!canSyncRemote) {
      return const ReceiptSyncResult(
        savedLocally: true,
        syncedToSheets: false,
        message: 'Guardado local. Sheets no configurado (modo demo).',
      );
    }

    String? url = voucher.attachmentUrl;
    try {
      if (url == null &&
          voucher.attachmentBytes != null &&
          voucher.attachmentBytes!.isNotEmpty) {
        url = await uploadAttachment(
          companyId: companyId,
          receiptId: voucher.id,
          fileName: voucher.attachmentLabel,
          bytes: voucher.attachmentBytes!,
          isPdf: voucher.isPdf,
        );
      }

      final invoiceIso = invoiceDateIsoLocal(voucher.invoiceDate);
      final expectedTab = sheetTabTitleForInvoice(voucher.invoiceDate);

      final callable = _functions.httpsCallable(
        'syncReceiptToSheet',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
      );
      final response = await callable.call(<String, dynamic>{
        'receiptId': voucher.id,
        'invoiceDate': invoiceIso,
        'businessId': voucher.businessId,
        'businessName': voucher.businessName,
        'grupo': 'Gastos',
        'area': voucher.area.labelEs,
        'categoria': voucher.category.labelEs,
        'proveedor': voucher.supplierName,
        'producto': voucher.product,
        'numeroFactura': voucher.invoiceNumber,
        'formaPago': voucher.paymentMethod.labelEs,
        'valorExento': voucher.exemptCents / 100.0,
        'valorGravado15': voucher.taxed15Cents / 100.0,
        'valorGravado18': voucher.taxed18Cents / 100.0,
        'descuento': voucher.discountCents / 100.0,
        'attachmentUrl': url,
        'notes': voucher.notes,
        'supplierName': voucher.supplierName,
        'invoiceNumber': voucher.invoiceNumber,
        'category': voucher.category.labelEs,
        'totalCents': voucher.totalCents,
      });

      final data = Map<String, dynamic>.from(response.data as Map);
      final sheetTitle = (data['sheetTitle'] as String?) ?? expectedTab;
      final businessKey = data['businessKey'] as String?;
      final destLabel = switch (businessKey) {
        'pepsi' => 'Pepsi',
        'tortilleria' => 'Tortillería',
        'sigua' => 'Sigua',
        _ => voucher.businessName,
      };

      return ReceiptSyncResult(
        savedLocally: true,
        attachmentUrl: url,
        sheetTitle: sheetTitle,
        syncedToSheets: true,
        message: 'Enviado · $destLabel · $sheetTitle',
      );
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint(
        'syncReceiptToSheet Functions error: ${e.code} ${e.message}\n$st',
      );
      return ReceiptSyncResult(
        savedLocally: true,
        attachmentUrl: url,
        syncedToSheets: false,
        message:
            'Guardado local. Sheets: ${e.message ?? e.code}. '
            'Revisa docs/google-sheets.md',
      );
    } catch (e, st) {
      debugPrint('syncReceiptToSheet error: $e\n$st');
      return ReceiptSyncResult(
        savedLocally: true,
        attachmentUrl: url,
        syncedToSheets: false,
        message: 'Guardado local. No se pudo sincronizar Sheets ($e).',
      );
    }
  }

  /// Reenvía un ingreso ya guardado a la pestaña "{Mes} {Año} ventas".
  Future<ReceiptSyncResult> pushIncomeEntry(IncomeEntry entry) {
    return syncIncomeToGoogleSheets(
      receiptId: entry.id,
      invoiceDate: entry.invoiceDate,
      businessId: entry.businessId,
      businessName: entry.businessName,
      cliente: entry.cliente,
      numeroFactura: entry.invoiceNumber,
      descripcion: entry.description,
      exemptCents: entry.exemptCents,
      taxed15Cents: entry.taxed15Cents,
      taxed18Cents: entry.taxed18Cents,
      discountCents: entry.discountCents,
      isvCents: entry.isvCents,
      totalCents: entry.totalCents,
      notes: entry.notes,
      attachmentUrl: entry.attachmentUrl,
      voided: entry.isVoided,
    );
  }

  /// Reenvía varios ingresos a Sheets (útil si el sync en segundo plano falló).
  Future<SheetPullResult> pushIncomesToSheets(List<IncomeEntry> entries) async {
    if (!canSyncRemote) {
      return const SheetPullResult(
        ok: false,
        message: 'Sheets no configurado (modo demo).',
      );
    }
    var ok = 0;
    var fail = 0;
    String? lastError;
    for (final e in entries) {
      if (e.isVoided) continue;
      final r = await pushIncomeEntry(e);
      if (r.syncedToSheets) {
        ok++;
      } else {
        fail++;
        lastError = r.message;
      }
    }
    if (fail == 0) {
      return SheetPullResult(
        ok: true,
        updated: ok,
        message:
            'Reenviados $ok ingresos a Sheets '
            '(pestaña «Mes Año ventas» de cada negocio).',
      );
    }
    return SheetPullResult(
      ok: ok > 0,
      updated: ok,
      message:
          'Reenviados $ok. Fallaron $fail'
          '${lastError != null ? ': $lastError' : '.'}',
    );
  }

  /// Importa ventas/gastos (y opcionalmente inventario) desde Sheets → app.
  Future<SheetPullResult> pullFromSheets({String? yearMonth}) async {
    if (!canSyncRemote) {
      return const SheetPullResult(
        ok: false,
        message: 'Sheets no configurado (modo demo).',
      );
    }
    try {
      final callable = _functions.httpsCallable(
        'pullSheetsNow',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 180)),
      );
      final resp = await callable.call(<String, dynamic>{
        if (yearMonth != null) 'yearMonth': yearMonth,
      });
      final data = Map<String, dynamic>.from(resp.data as Map? ?? {});
      final results = data['results'] as List<dynamic>? ?? const [];
      var updated = 0;
      var created = 0;
      for (final r in results) {
        if (r is! Map) continue;
        final map = Map<String, dynamic>.from(r);
        for (final key in ['ventas', 'gastos']) {
          final block = map[key];
          if (block is Map) {
            updated += (block['updated'] as num?)?.toInt() ?? 0;
            created += (block['created'] as num?)?.toInt() ?? 0;
          }
        }
        final inv = map['inventory'];
        if (inv is Map) {
          final stock = inv['stock'];
          final moves = inv['movements'];
          if (stock is Map) {
            updated += (stock['updated'] as num?)?.toInt() ?? 0;
            created += (stock['created'] as num?)?.toInt() ?? 0;
          }
          if (moves is Map) {
            updated += (moves['updated'] as num?)?.toInt() ?? 0;
            created += (moves['created'] as num?)?.toInt() ?? 0;
          }
        }
      }
      return SheetPullResult(
        ok: true,
        updated: updated,
        created: created,
        message: 'Desde Sheets: $updated actualizados, $created nuevos.',
      );
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint('pullSheetsNow: ${e.code} ${e.message}\n$st');
      return SheetPullResult(ok: false, message: e.message ?? e.code);
    } catch (e, st) {
      debugPrint('pullSheetsNow: $e\n$st');
      return SheetPullResult(ok: false, message: '$e');
    }
  }

  Future<SheetPullResult> importFinanceFromSheet({
    required String businessId,
    required String businessName,
    String kind = 'all',
    String? yearMonth,
  }) async {
    if (!canSyncRemote) {
      return const SheetPullResult(
        ok: false,
        message: 'Sheets no configurado (modo demo).',
      );
    }
    try {
      final callable = _functions.httpsCallable(
        'importFinanceFromSheet',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 120)),
      );
      final resp = await callable.call(<String, dynamic>{
        'businessId': businessId,
        'businessName': businessName,
        'kind': kind,
        if (yearMonth != null) 'yearMonth': yearMonth,
      });
      final data = Map<String, dynamic>.from(resp.data as Map? ?? {});
      if (data['totals'] is Map) {
        final t = Map<String, dynamic>.from(data['totals'] as Map);
        final u = (t['updated'] as num?)?.toInt() ?? 0;
        final c = (t['created'] as num?)?.toInt() ?? 0;
        return SheetPullResult(
          ok: true,
          updated: u,
          created: c,
          message: 'Finanzas: $u actualizados, $c nuevos.',
        );
      }
      final u = (data['updated'] as num?)?.toInt() ?? 0;
      final c = (data['created'] as num?)?.toInt() ?? 0;
      return SheetPullResult(
        ok: true,
        updated: u,
        created: c,
        message: 'Finanzas: $u actualizados, $c nuevos.',
      );
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint('importFinanceFromSheet: ${e.code} ${e.message}\n$st');
      return SheetPullResult(ok: false, message: e.message ?? e.code);
    } catch (e, st) {
      debugPrint('importFinanceFromSheet: $e\n$st');
      return SheetPullResult(ok: false, message: '$e');
    }
  }
}

class SheetPullResult {
  const SheetPullResult({
    required this.ok,
    this.message,
    this.updated = 0,
    this.created = 0,
  });

  final bool ok;
  final String? message;
  final int updated;
  final int created;
}
