import '../core/constants/api_config.dart';
import 'api/rr_api.dart';
import 'auth_service.dart';
import 'delivery_service.dart';

/// Everything the entrepreneur screens show, for the signed-in entrepreneur.
///
/// The entrepreneur is the Entrepreneur record whose `user` is the signed-in
/// user; her orders and invoices are those of its linked Customer.
class EntrepreneurData {
  EntrepreneurData({
    required this.doc,
    required this.orders,
    required this.invoices,
    required this.deliveries,
    required this.received,
    required this.itemNames,
  });

  final Map<String, dynamic> doc;

  /// Sales Orders of her customer, newest first (all statuses).
  final List<Map<String, dynamic>> orders;

  /// Submitted Sales Invoices of her customer, newest first.
  final List<Map<String, dynamic>> invoices;

  /// Open and recent deliveries for her customer.
  final List<DeliveryRecord> deliveries;

  /// Quantity received per item code (submitted Delivery Notes).
  final Map<String, num> received;
  final Map<String, String> itemNames;

  String get id => str(doc['name']);
  String get name => str(doc['full_name'], id);
  String get customer => str(doc['customer']);

  num get receivedTotal => received.values.fold<num>(0, (a, b) => a + b);

  int get pendingOrders =>
      orders.where((o) => toInt(o['docstatus']) == 0).length +
      deliveries.where((d) => d.stage != DeliveryStage.delivered).length;

  num get outstanding =>
      invoices.fold<num>(0, (s, i) => s + toNum(i['outstanding_amount']));

  num invoicedSince(DateTime from) => invoices
      .where((i) => !(DateTime.tryParse(str(i['posting_date'])) ?? from).isBefore(from))
      .fold<num>(0, (s, i) => s + toNum(i['grand_total']));

  /// Delivery for a Sales Order, if it has reached logistics.
  DeliveryRecord? deliveryFor(String salesOrder) {
    for (final d in deliveries) {
      if (d.salesOrder == salesOrder) return d;
    }
    return null;
  }
}

class EntrepreneurService {
  EntrepreneurService._();

  static Map<String, dynamic>? _doc;

  /// The signed-in entrepreneur's Entrepreneur document.
  static Future<Map<String, dynamic>> current({bool refresh = false}) async {
    if (!refresh && _doc != null) return _doc!;
    String? name;
    if (ApiConfig.usesApiToken && ApiConfig.devEntrepreneur.isNotEmpty) {
      name = ApiConfig.devEntrepreneur;
    } else {
      final user = AuthService.instance.currentUser?.user ?? '';
      if (user.isNotEmpty) {
        final page = await RrApi.docs.getList(Doctypes.entrepreneur,
            filters: {'user': user}, pageLength: 1);
        if (page.rows.isNotEmpty) name = page.rows.first['name'].toString();
      }
      if (name == null && ApiConfig.usesApiToken) {
        // Token mode: act as the first entrepreneur that has a customer.
        for (final e in await RrApi.entrepreneurs(refresh: true)) {
          if (str(e['customer']).isNotEmpty) {
            name = e['name'].toString();
            break;
          }
        }
      }
    }
    if (name == null) {
      throw const ApiException(
        'No Entrepreneur record is linked to this user. Ask the admin to set '
        'your user on your Entrepreneur profile.',
        statusCode: 404,
      );
    }
    return _doc = await RrApi.docs.getDocument(Doctypes.entrepreneur, name);
  }

  static void clear() => _doc = null;

  static Future<EntrepreneurData> load({bool refresh = true}) async {
    final doc = await current(refresh: refresh);
    final customer = str(doc['customer']);
    if (customer.isEmpty) {
      return EntrepreneurData(
        doc: doc,
        orders: const [],
        invoices: const [],
        deliveries: const [],
        received: const {},
        itemNames: const {},
      );
    }
    final results = await Future.wait<Object>([
      RrApi.all(Doctypes.salesOrder,
          filters: {'customer': customer}, sortBy: 'transaction_date', sortOrder: 'desc'),
      RrApi.all(Doctypes.salesInvoice,
          filters: {'customer': customer, 'docstatus': 1},
          sortBy: 'posting_date',
          sortOrder: 'desc'),
      DeliveryService.load(customer: customer),
      RrApi.all(Doctypes.item),
    ]);
    final deliveries = results[2] as List<DeliveryRecord>;
    final notes = await RrApi.documents(
      Doctypes.deliveryNote,
      deliveries
          .where((d) => d.submitted && d.deliveryNote != null)
          .map((d) => {'name': d.deliveryNote}),
    );
    final received = <String, num>{};
    for (final n in notes) {
      for (final r in (n['items'] as List? ?? const []).whereType<Map>()) {
        final code = str(r['item_code']);
        received[code] = (received[code] ?? 0) + toNum(r['qty']);
      }
    }
    return EntrepreneurData(
      doc: doc,
      orders: results[0] as List<Map<String, dynamic>>,
      invoices: results[1] as List<Map<String, dynamic>>,
      deliveries: deliveries,
      received: received,
      itemNames: {
        for (final i in results[3] as List<Map<String, dynamic>>)
          i['name'].toString(): str(i['item_name'], i['name'].toString()),
      },
    );
  }
}
