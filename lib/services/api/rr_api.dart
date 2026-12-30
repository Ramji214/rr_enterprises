import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'api_client.dart';

import 'api_exception.dart';
import 'documents_api.dart';

export 'api_client.dart';
export 'api_exception.dart';
export 'documents_api.dart';

/// Frappe doctypes behind the app's screens (rr_enterprise.mobile_api).
///
/// App concept -> ERP doctype:
///   Women entrepreneur  -> Entrepreneur
///   Order / replenishment request -> Sales Order (customer = entrepreneur's
///                          customer; Draft = pending, submitted = approved)
///   Product             -> Item (+ Item Group, UOM)
///   Kit                 -> Product Bundle
///   Stock               -> Bin (on hand), Stock Entry (movements),
///                          Stock Ledger Entry (history)
///   Dispatch / delivery -> Delivery Note
///   Goods received      -> Goods Receipt Note
///   Payment             -> Payment Entry
class Doctypes {
  Doctypes._();

  static const entrepreneur = 'Entrepreneur';
  static const salesOrder = 'Sales Order';
  static const salesInvoice = 'Sales Invoice';
  static const deliveryNote = 'Delivery Note';
  static const customer = 'Customer';
  static const lead = 'Lead';
  static const purchaseOrder = 'Purchase Order';
  static const purchaseInvoice = 'Purchase Invoice';
  static const goodsReceiptNote = 'Goods Receipt Note';
  static const supplier = 'Supplier';
  static const paymentEntry = 'Payment Entry';
  static const stockEntry = 'Stock Entry';
  static const item = 'Item';
  static const bin = 'Bin';
  static const warehouse = 'Warehouse';
  static const stockLedgerEntry = 'Stock Ledger Entry';
  static const company = 'Company';
  static const itemGroup = 'Item Group';
  static const uom = 'UOM';
  static const productBundle = 'Product Bundle';
}

/// Small shared calls built on [DocumentsApi].
class RrApi {
  RrApi._();

  static DocumentsApi get docs => DocumentsApi.instance;

  /// Every row of [doctype] matching [filters], reading pages of 100 up to
  /// [limit] rows.
  static Future<List<Map<String, dynamic>>> all(
    String doctype, {
    Object? filters,
    String? search,
    String? sortBy,
    String? sortOrder,
    int limit = 500,
  }) async {
    final rows = <Map<String, dynamic>>[];
    var start = 0;
    while (rows.length < limit) {
      final page = await docs.getList(
        doctype,
        filters: filters,
        search: search,
        sortBy: sortBy,
        sortOrder: sortOrder,
        start: start,
        pageLength: 100,
      );
      rows.addAll(page.rows);
      if (!page.hasMore || page.rows.isEmpty) break;
      start += page.rows.length;
    }
    return rows;
  }

  static String? _defaultCompany;

  /// The first Company, used as the default for new transactions.
  static Future<String> defaultCompany() async {
    if (_defaultCompany != null) return _defaultCompany!;
    final page = await docs.getList(Doctypes.company, pageLength: 1);
    if (page.rows.isEmpty) {
      throw const ApiException('No Company is set up on the server.');
    }
    return _defaultCompany = page.rows.first['name'].toString();
  }

  static List<Map<String, dynamic>>? _entrepreneurs;

  /// Every Entrepreneur as a full document (the list view carries only a
  /// few columns; screens need phone, city, customer and supplier).
  static Future<List<Map<String, dynamic>>> entrepreneurs({
    bool refresh = false,
  }) async {
    if (!refresh && _entrepreneurs != null) return _entrepreneurs!;
    final rows = await all(Doctypes.entrepreneur, sortBy: 'modified', sortOrder: 'desc');
    final docs = await Future.wait(rows.map(
      (r) => docs_.getDocument(Doctypes.entrepreneur, r['name'].toString()),
    ));
    return _entrepreneurs = docs;
  }

  static void clearEntrepreneurCache() => _entrepreneurs = null;

  /// Full documents for [rows] of [doctype] (e.g. to read child items).
  static Future<List<Map<String, dynamic>>> documents(
    String doctype,
    Iterable<Map<String, dynamic>> rows,
  ) =>
      Future.wait(rows.map((r) => docs_.getDocument(doctype, r['name'].toString())));

  /// Stock on hand per item code, summed over warehouses (from Bin).
  static Future<Map<String, num>> stockByItem({String? warehouse}) async {
    final bins = await all(
      Doctypes.bin,
      filters: warehouse == null ? null : {'warehouse': warehouse},
    );
    final out = <String, num>{};
    for (final b in bins) {
      final code = b['item_code'].toString();
      out[code] = (out[code] ?? 0) + toNum(b['actual_qty']);
    }
    return out;
  }

  static DocumentsApi get docs_ => DocumentsApi.instance;

  static const _salesOrderModule =
      'rr_enterprise.rr_enterprises.doctype.sales_order.sales_order';
  static const _purchaseOrderModule =
      'rr_enterprise.rr_enterprises.doctype.purchase_order.purchase_order';

  /// Draft Delivery Note mapped from a submitted Sales Order (rows keep
  /// their sales_order link, so the order's % delivered updates on submit).
  /// The mobile API cannot set those links, so the mapped document is saved
  /// with frappe.client.insert.
  static Future<Map<String, dynamic>> deliveryNoteFromOrder(
    String salesOrder, {
    required String invoiceNo,
    required String invoiceAttachment,
    String? remarks,
    String? postingDate,
  }) =>
      _insertMapped(
        '$_salesOrderModule.make_delivery_note',
        salesOrder,
        {
          'invoice_no': invoiceNo,
          'invoice_attachment': invoiceAttachment,
          'remarks': ?remarks,
          'posting_date': ?postingDate,
        },
      );

  /// Draft Goods Receipt Note mapped from a submitted Purchase Order.
  static Future<Map<String, dynamic>> goodsReceiptFromOrder(
    String purchaseOrder, {
    required String invoiceNo,
    required String invoiceAttachment,
    String? remarks,
    String? postingDate,
  }) =>
      _insertMapped(
        '$_purchaseOrderModule.make_goods_receipt_note',
        purchaseOrder,
        {
          'invoice_no': invoiceNo,
          'invoice_attachment': invoiceAttachment,
          'remarks': ?remarks,
          'posting_date': ?postingDate,
        },
      );

  static Future<Map<String, dynamic>> _insertMapped(
    String method,
    String source,
    Map<String, dynamic> values,
  ) async {
    final mapped = await ApiClient.instance.post(method, body: {'source_name': source});
    final doc = mapped.data is Map
        ? Map<String, dynamic>.from(mapped.data as Map)
        : throw const ApiException('The server could not prepare the document.');
    doc.addAll(values);
    final saved = await ApiClient.instance.post('frappe.client.insert', body: {'doc': doc});
    return saved.data is Map ? Map<String, dynamic>.from(saved.data as Map) : const {};
  }

  static Future<List<String>> names(String doctype, {Object? filters}) async =>
      (await all(doctype, filters: filters))
          .map((r) => r['name'].toString())
          .toList();
}

// ---------------------------------------------------------------------------
// Value helpers
// ---------------------------------------------------------------------------

String str(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  return text.isEmpty ? fallback : text;
}

num toNum(dynamic value) {
  if (value is num) return value;
  return num.tryParse(value?.toString() ?? '') ?? 0;
}

int toInt(dynamic value) => toNum(value).round();

/// `2026-11-16` -> `16 Nov 2026`.
String fmtDate(dynamic value, [String fallback = '-']) {
  final date = DateTime.tryParse(value?.toString() ?? '');
  if (date == null) return fallback;
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${date.day.toString().padLeft(2, '0')} ${months[date.month - 1]} ${date.year}';
}

/// Date as the server expects it: `yyyy-MM-dd`.
String apiDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String today() => apiDate(DateTime.now());

/// Indian digit grouping: 1234567 -> 12,34,567.
String groupDigits(num value, {int decimals = 0}) {
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(decimals);
  final parts = fixed.split('.');
  var whole = parts.first;
  if (whole.length > 3) {
    final last3 = whole.substring(whole.length - 3);
    var rest = whole.substring(0, whole.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    whole = '${groups.join(',')},$last3';
  }
  final out = parts.length > 1 ? '$whole.${parts[1]}' : whole;
  return negative ? '-$out' : out;
}

/// ₹12,34,567
String fmtMoney(dynamic value) {
  final n = toNum(value);
  return '₹${groupDigits(n, decimals: n % 1 == 0 ? 0 : 2)}';
}

/// ₹1.20 Cr, ₹4.5 L, ₹12,000
String fmtMoneyCompact(dynamic value) {
  final n = toNum(value);
  if (n.abs() >= 10000000) return '₹${(n / 10000000).toStringAsFixed(2)} Cr';
  if (n.abs() >= 100000) return '₹${(n / 100000).toStringAsFixed(2)} L';
  return fmtMoney(n);
}

String fmtQty(dynamic value) {
  final n = toNum(value);
  return n % 1 == 0 ? groupDigits(n) : n.toStringAsFixed(2);
}

// ---------------------------------------------------------------------------
// UI helpers
// ---------------------------------------------------------------------------

void showApiError(BuildContext context, Object error) {
  if (!context.mounted) return;
  final message = error is ApiException ? _withFieldErrors(error) : '$error';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: Colors.red.shade700,
    ));
}

String _withFieldErrors(ApiException e) {
  if (e.errors.isEmpty) return e.message;
  return '${e.message}\n${e.errors.entries.map((x) => '${x.key}: ${x.value}').join('\n')}';
}

void showMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Runs [action] behind a progress dialog; shows the server error on failure.
/// Returns the result, or null when it failed.
Future<T?> runWithProgress<T>(
  BuildContext context,
  Future<T> Function() action, {
  String? success,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  try {
    final result = await action();
    navigator.pop();
    if (success != null && context.mounted) showMessage(context, success);
    return result;
  } catch (e) {
    navigator.pop();
    if (context.mounted) showApiError(context, e);
    return null;
  }
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700)
              : null,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return result == true;
}

/// Spinner, error with retry, or [child].
class ApiStateView extends StatelessWidget {
  const ApiStateView({
    super.key,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.child,
    this.compact = false,
  });

  final bool loading;
  final Object? error;
  final VoidCallback onRetry;
  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 16 : 60),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    if (error != null) {
      return ApiErrorBox(error: error!, onRetry: onRetry);
    }
    return child;
  }
}

class ApiErrorBox extends StatelessWidget {
  const ApiErrorBox({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF5C2BE)),
      ),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded, color: Color(0xFFB3261E), size: 34),
          const SizedBox(height: 8),
          Text(
            error is ApiException ? (error as ApiException).message : '$error',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Color(0xFF5F2120)),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

/// A dropdown of [doctype] record names loaded from the server.
class LinkDropdown extends StatefulWidget {
  const LinkDropdown({
    super.key,
    required this.doctype,
    required this.label,
    required this.value,
    required this.onChanged,
    this.filters,
    this.labelField,
    this.required = false,
  });

  final String doctype;
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final Object? filters;

  /// Row field to show instead of the name (e.g. `item_name`).
  final String? labelField;
  final bool required;

  @override
  State<LinkDropdown> createState() => _LinkDropdownState();
}

class _LinkDropdownState extends State<LinkDropdown> {
  List<Map<String, dynamic>> _rows = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await RrApi.all(widget.doctype, filters: widget.filters);
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = _rows.map((r) => r['name'].toString()).toList();
    final value = names.contains(widget.value) ? widget.value : null;
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: widget.label,
        border: const OutlineInputBorder(),
        suffixIcon: _loading
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : _error != null
                ? IconButton(
                    tooltip: 'Reload',
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                  )
                : null,
        helperText: _error != null ? 'Could not load ${widget.label}' : null,
      ),
      items: _rows.map((r) {
        final name = r['name'].toString();
        final label = widget.labelField == null
            ? name
            : str(r[widget.labelField], name);
        return DropdownMenuItem(
          value: name,
          child: Text(
            label == name ? name : '$label ($name)',
            overflow: TextOverflow.ellipsis,
          ),
        );
      }).toList(),
      validator: widget.required
          ? (v) => (v == null || v.isEmpty) ? '${widget.label} is required' : null
          : null,
      onChanged: widget.onChanged,
    );
  }
}


/// Lets the user pick a file (image or PDF) and uploads it as a private
/// File. Returns its file_url, or null when cancelled or failed.
Future<String?> pickAndUploadFile(BuildContext context) async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
  );
  if (file == null || !context.mounted) return null;
  return runWithProgress(context, () async {
    final bytes = await file.readAsBytes();
    return ApiClient.instance.uploadFile(filename: file.name, bytes: bytes);
  }, success: '${file.name} uploaded');
}

/// Logistics details kept in a Delivery Note's remarks, since the ERP has no
/// courier/tracking fields yet. One line: `[Logistics] status=..; courier=..;
/// tracking=..`, followed by free-text notes.
class LogisticsRemarks {
  LogisticsRemarks({this.status = '', this.courier = '', this.tracking = '', this.notes = ''});

  String status;
  String courier;
  String tracking;
  String notes;

  static const _tag = '[Logistics]';

  factory LogisticsRemarks.parse(dynamic remarks) {
    final text = str(remarks);
    final lines = text.split('\n');
    final out = LogisticsRemarks();
    final rest = <String>[];
    for (final line in lines) {
      if (line.startsWith(_tag)) {
        for (final part in line.substring(_tag.length).split(';')) {
          final kv = part.split('=');
          if (kv.length < 2) continue;
          final value = kv.sublist(1).join('=').trim();
          switch (kv.first.trim()) {
            case 'status':
              out.status = value;
            case 'courier':
              out.courier = value;
            case 'tracking':
              out.tracking = value;
          }
        }
      } else {
        rest.add(line);
      }
    }
    out.notes = rest.join('\n').trim();
    return out;
  }

  String format() {
    final tag = '$_tag status=$status; courier=$courier; tracking=$tracking';
    return notes.trim().isEmpty ? tag : '$tag\n${notes.trim()}';
  }
}
