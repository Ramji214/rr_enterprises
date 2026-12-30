import 'api/rr_api.dart';

/// Delivery stages the app shows, stored on the ERP as:
///   Order Placed           submitted Sales Order, no Delivery Note yet
///   Packed / Dispatched / In Transit / Awaiting Confirmation / Delivery Issue
///                          draft Delivery Note, stage in its remarks
///                          (see [LogisticsRemarks])
///   Delivered              submitted Delivery Note
class DeliveryStage {
  DeliveryStage._();

  static const orderPlaced = 'Order Placed';
  static const packed = 'Packed';
  static const dispatched = 'Dispatched';
  static const inTransit = 'In Transit';
  static const awaiting = 'Awaiting Confirmation';
  static const issue = 'Delivery Issue';
  static const delivered = 'Delivered';
}

class DeliveryRecord {
  DeliveryRecord({
    required this.salesOrder,
    required this.deliveryNote,
    required this.customer,
    required this.entrepreneur,
    required this.date,
    required this.quantity,
    required this.amount,
    required this.items,
    required this.info,
    required this.submitted,
    required this.modified,
  });

  final String salesOrder;
  final String? deliveryNote;
  final String customer;
  final Map<String, dynamic> entrepreneur;
  final DateTime date;
  final num quantity;
  final num amount;

  /// "Item name × qty" lines.
  final List<String> items;
  final LogisticsRemarks info;
  final bool submitted;
  final String? modified;

  String get id => salesOrder.isNotEmpty ? salesOrder : (deliveryNote ?? '');

  String get name => str(entrepreneur['full_name'], customer);
  String get phone => str(entrepreneur['mobile_no'], 'Not available');
  String get address {
    final parts = [
      entrepreneur['address_line_1'],
      entrepreneur['address_line_2'],
      entrepreneur['city'],
      entrepreneur['state'],
      entrepreneur['pincode'],
    ].map(str).where((x) => x.isNotEmpty);
    return parts.isEmpty ? 'Not available' : parts.join(', ');
  }

  String get stage {
    if (deliveryNote == null) return DeliveryStage.orderPlaced;
    if (submitted) return DeliveryStage.delivered;
    final s = info.status;
    const known = [
      DeliveryStage.packed,
      DeliveryStage.dispatched,
      DeliveryStage.inTransit,
      DeliveryStage.awaiting,
      DeliveryStage.issue,
    ];
    return known.contains(s) ? s : DeliveryStage.packed;
  }

  /// Creates the Delivery Note from the Sales Order (stage Packed).
  Future<String> createNote({
    required String invoiceNo,
    required String invoiceAttachment,
    String notes = '',
  }) async {
    final saved = await RrApi.deliveryNoteFromOrder(
      salesOrder,
      invoiceNo: invoiceNo,
      invoiceAttachment: invoiceAttachment,
      postingDate: today(),
      remarks: LogisticsRemarks(status: DeliveryStage.packed, notes: notes).format(),
    );
    return saved['name'].toString();
  }

  /// Moves a draft Delivery Note to [stage], keeping other details unless
  /// given.
  Future<void> setStage(
    String stage, {
    String? courier,
    String? tracking,
    String? notes,
  }) async {
    final next = LogisticsRemarks(
      status: stage,
      courier: courier ?? info.courier,
      tracking: tracking ?? info.tracking,
      notes: notes ?? info.notes,
    );
    await RrApi.docs.updateDocument(Doctypes.deliveryNote, deliveryNote!, {
      'remarks': next.format(),
      'modified': ?modified,
    });
  }

  /// Confirms receipt: submits the Delivery Note, which moves the stock and
  /// updates the Sales Order's % delivered.
  Future<void> confirmDelivered({String? notes}) async {
    if (notes != null && notes.trim().isNotEmpty) {
      await setStage(DeliveryStage.delivered, notes: notes);
    }
    await RrApi.docs.submitDocument(Doctypes.deliveryNote, deliveryNote!);
  }
}

class DeliveryService {
  DeliveryService._();

  /// Open Sales Orders and their Delivery Notes, newest first. Pass
  /// [customer] to see one entrepreneur's deliveries only; [includeDelivered]
  /// adds submitted Delivery Notes (the latest 50).
  static Future<List<DeliveryRecord>> load({
    String? customer,
    bool includeDelivered = true,
  }) async {
    final results = await Future.wait([
      RrApi.all(Doctypes.salesOrder, filters: [
        ['docstatus', '=', 1],
        ['per_delivered', '<', 100],
        if (customer != null) ['customer', '=', customer],
      ]),
      RrApi.all(
        Doctypes.deliveryNote,
        filters: [
          ['docstatus', includeDelivered ? '<' : '=', includeDelivered ? 2 : 0],
          if (customer != null) ['customer', '=', customer],
        ],
        sortBy: 'posting_date',
        sortOrder: 'desc',
        limit: 50,
      ),
      RrApi.entrepreneurs(),
    ]);
    final notes = await RrApi.documents(Doctypes.deliveryNote, results[1]);
    final byCustomer = {
      for (final e in results[2])
        if (str(e['customer']).isNotEmpty) str(e['customer']): e,
    };

    final withNote = <String>{};
    for (final dn in notes.where((d) => toInt(d['docstatus']) == 0)) {
      for (final row in (dn['items'] as List? ?? const []).whereType<Map>()) {
        if (str(row['sales_order']).isNotEmpty) withNote.add(str(row['sales_order']));
      }
    }
    final orders = await RrApi.documents(
      Doctypes.salesOrder,
      results[0].where((o) => !withNote.contains(o['name'])),
    );

    List<String> lines(Map<String, dynamic> d) => [
          for (final r in (d['items'] as List? ?? const []).whereType<Map>())
            '${str(r['item_name'], str(r['item_code']))} × ${fmtQty(r['qty'])}',
        ];

    final list = <DeliveryRecord>[
      for (final o in orders)
        DeliveryRecord(
          salesOrder: str(o['name']),
          deliveryNote: null,
          customer: str(o['customer']),
          entrepreneur: byCustomer[str(o['customer'])] ?? const {},
          date: DateTime.tryParse(str(o['transaction_date'])) ?? DateTime.now(),
          quantity: toNum(o['total_qty']),
          amount: toNum(o['grand_total']),
          items: lines(o),
          info: LogisticsRemarks(),
          submitted: false,
          modified: str(o['modified']),
        ),
      for (final dn in notes)
        DeliveryRecord(
          salesOrder: (dn['items'] as List? ?? const [])
              .whereType<Map>()
              .map((r) => str(r['sales_order']))
              .firstWhere((x) => x.isNotEmpty, orElse: () => ''),
          deliveryNote: str(dn['name']),
          customer: str(dn['customer']),
          entrepreneur: byCustomer[str(dn['customer'])] ?? const {},
          date: DateTime.tryParse(str(dn['posting_date'])) ?? DateTime.now(),
          quantity: toNum(dn['total_qty']),
          amount: toNum(dn['grand_total']),
          items: lines(dn),
          info: LogisticsRemarks.parse(dn['remarks']),
          submitted: toInt(dn['docstatus']) == 1,
          modified: str(dn['modified']),
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }
}
