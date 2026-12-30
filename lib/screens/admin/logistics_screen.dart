
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';

class LogisticsScreen extends StatefulWidget {
  const LogisticsScreen({super.key});

  @override
  State<LogisticsScreen> createState() => _LogisticsScreenState();
}

class _LogisticsScreenState extends State<LogisticsScreen> {
  /// Pending = submitted Sales Order not yet fully delivered and with no
  /// Delivery Note. Packed / Dispatched / In Transit / Delivery Issue =
  /// draft Delivery Note (stage kept in its remarks). Delivered = submitted
  /// Delivery Note.
  List<Map<String, dynamic>> _deliveries = [];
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
      final results = await Future.wait([
        RrApi.all(Doctypes.salesOrder, filters: [
          ['docstatus', '=', 1],
          ['per_delivered', '<', 100],
        ]),
        RrApi.all(Doctypes.deliveryNote,
            filters: [['docstatus', '<', 2]], sortBy: 'posting_date', sortOrder: 'desc'),
        RrApi.entrepreneurs(),
      ]);
      final notes = await RrApi.documents(Doctypes.deliveryNote, results[1]);
      final byCustomer = {
        for (final e in results[2])
          if (str(e['customer']).isNotEmpty) str(e['customer']): e,
      };
      final openOrders = <String>{};
      for (final dn in notes.where((d) => toInt(d['docstatus']) == 0)) {
        for (final row in (dn['items'] as List? ?? const []).whereType<Map>()) {
          if (str(row['sales_order']).isNotEmpty) openOrders.add(str(row['sales_order']));
        }
      }
      final orders = await RrApi.documents(
        Doctypes.salesOrder,
        results[0].where((o) => !openOrders.contains(o['name'])),
      );

      Map<String, dynamic> base(Map<String, dynamic> d) {
        final e = byCustomer[str(d['customer'])] ?? const <String, dynamic>{};
        final address = [e['address_line_1'], e['city'], e['state']]
            .map(str)
            .where((x) => x.isNotEmpty)
            .join(', ');
        return {
          'entrepreneur': str(e['full_name'], str(d['customer'])),
          'entrepreneurId': str(e['name'], str(d['customer'])),
          'phone': str(e['mobile_no'], 'Not available'),
          'address': address.isEmpty ? 'Not available' : address,
          'kitPrice': toNum(d['grand_total']),
          'quantity': toNum(d['total_qty']),
        };
      }

      final list = <Map<String, dynamic>>[
        for (final o in orders)
          {
            ...base(o),
            'orderId': str(o['name']),
            'salesOrder': str(o['name']),
            'deliveryNote': null,
            'status': 'Pending',
            'courier': '',
            'tracking': '',
            'dispatchDate': null,
            'notes': '',
          },
        for (final dn in notes)
          () {
            final info = LogisticsRemarks.parse(dn['remarks']);
            final rows = (dn['items'] as List? ?? const []).whereType<Map>();
            final so = rows.map((r) => str(r['sales_order'])).firstWhere(
                  (x) => x.isNotEmpty,
                  orElse: () => '',
                );
            final submitted = toInt(dn['docstatus']) == 1;
            return <String, dynamic>{
              ...base(dn),
              'orderId': so.isEmpty ? str(dn['name']) : '$so • ${dn['name']}',
              'salesOrder': so,
              'deliveryNote': str(dn['name']),
              'modified': dn['modified'],
              'status': submitted
                  ? 'Delivered'
                  : (info.status.isEmpty || info.status == 'Delivered' ? 'Packed' : info.status),
              'courier': info.courier,
              'tracking': info.tracking,
              'dispatchDate': DateTime.tryParse(str(dn['posting_date'])),
              'notes': info.notes,
            };
          }(),
      ];
      if (!mounted) return;
      setState(() => _deliveries = list);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  final List<String> _statuses = [
    'All',
    'Pending',
    'Packed',
    'Dispatched',
    'In Transit',
    'Delivered',
    'Delivery Issue',
  ];

  String _selectedFilter = 'All';
  String _searchQuery = '';

  int get _pendingCount => _deliveries
      .where((item) =>
          item['status'] == 'Pending' || item['status'] == 'Packed')
      .length;

  int get _inTransitCount => _deliveries
      .where((item) =>
          item['status'] == 'Dispatched' ||
          item['status'] == 'In Transit')
      .length;

  int get _deliveredCount =>
      _deliveries.where((item) => item['status'] == 'Delivered').length;

  List<Map<String, dynamic>> get _filteredDeliveries {
    final query = _searchQuery.toLowerCase().trim();

    return _deliveries.where((item) {
      final matchesSearch =
          item['orderId'].toString().toLowerCase().contains(query) ||
          item['entrepreneur'].toString().toLowerCase().contains(query) ||
          item['entrepreneurId'].toString().toLowerCase().contains(query) ||
          item['tracking'].toString().toLowerCase().contains(query);

      final matchesStatus = _selectedFilter == 'All' ||
          item['status'] == _selectedFilter;

      return matchesSearch && matchesStatus;
    }).toList();
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'Not dispatched';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Pending':
        return Colors.orange;
      case 'Packed':
        return AppTheme.primaryBlue;
      case 'Dispatched':
        return Colors.indigo;
      case 'In Transit':
        return Colors.deepPurple;
      case 'Delivered':
        return Colors.green;
      case 'Delivery Issue':
        return Colors.red;
      default:
        return AppTheme.mutedGray;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'Pending':
        return Icons.hourglass_empty;
      case 'Packed':
        return Icons.inventory_2_outlined;
      case 'Dispatched':
        return Icons.local_shipping_outlined;
      case 'In Transit':
        return Icons.route_outlined;
      case 'Delivered':
        return Icons.check_circle_outline;
      case 'Delivery Issue':
        return Icons.error_outline;
      default:
        return Icons.local_shipping_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final deliveries = _filteredDeliveries;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        title: const Text(
          'Logistics',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading || _error != null
          ? ApiStateView(
              loading: _loading,
              error: _error,
              onRetry: _load,
              child: const SizedBox.shrink(),
            )
          : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.darkBlue, AppTheme.primaryBlue],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.local_shipping_outlined,
                  color: Colors.white,
                  size: 34,
                ),
                SizedBox(height: 12),
                Text(
                  'Dispatch & Delivery',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Manage kit dispatches and track delivery progress.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: _summaryCard(
                  'To process',
                  '$_pendingCount',
                  Icons.inventory_2_outlined,
                  Colors.orange,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _summaryCard(
                  'In delivery',
                  '$_inTransitCount',
                  Icons.local_shipping_outlined,
                  AppTheme.primaryBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _summaryCard(
            'Delivered',
            '$_deliveredCount',
            Icons.check_circle_outline,
            Colors.green,
            fullWidth: true,
          ),

          const SizedBox(height: 24),

          const Text(
            'Delivery Orders',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: AppTheme.darkBlue,
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            onChanged: (value) => setState(() => _searchQuery = value),
            decoration: InputDecoration(
              hintText: 'Search order, entrepreneur or tracking ID',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _statuses.map((status) {
                final selected = status == _selectedFilter;

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(status),
                    selected: selected,
                    selectedColor: AppTheme.darkBlue,
                    backgroundColor: Colors.white,
                    showCheckmark: false,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : AppTheme.darkBlue,
                      fontSize: 12,
                    ),
                    onSelected: (_) {
                      setState(() => _selectedFilter = status);
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 14),

          Text(
            '${deliveries.length} order(s)',
            style: const TextStyle(color: AppTheme.mutedGray),
          ),
          const SizedBox(height: 10),

          if (deliveries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: Text('No matching delivery orders.')),
            )
          else
            ...deliveries.map(_deliveryCard),

          const SizedBox(height: 10),
          const Text(
            'Live from the ERP: open Sales Orders and Delivery Notes. Courier and tracking are kept in the Delivery Note remarks.',
            style: TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 12,
            ),
          ),
        ],
      ),
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: 3,
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.primaryBlue.withValues(alpha: 0.15),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              context.go('/admin');
              break;
            case 1:
              context.go('/admin/entrepreneurs');
              break;
            case 2:
              context.go('/admin/orders');
              break;
            case 3:
              context.go('/admin/logistics');
              break;
            case 4:
              context.go('/admin/inventory');
              break;
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Women',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping),
            label: 'Logistics',
          ),
          NavigationDestination(
            icon: Icon(Icons.apps_outlined),
            selectedIcon: Icon(Icons.apps),
            label: 'Modules',
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(
    String title,
    String value,
    IconData icon,
    Color color, {
    bool fullWidth = false,
  }) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0E5ED)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedGray,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.black,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(String status) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_statusIcon(status), size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            status,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _deliveryCard(Map<String, dynamic> item) {
    final status = item['status'].toString();
    final isDelivered = status == 'Delivered';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE0E5ED)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppTheme.darkBlue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['orderId'].toString(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: AppTheme.darkBlue,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item['entrepreneur'].toString(),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      item['entrepreneurId'].toString(),
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _statusBadge(status),
            ],
          ),

          const Divider(height: 24),

          _detailRow('Quantity', '${fmtQty(item['quantity'])} units'),
          _detailRow('Order value', fmtMoney(item['kitPrice'])),
          _detailRow('Delivery address', item['address'].toString()),

          if (item['courier'].toString().isNotEmpty)
            _detailRow('Courier', item['courier'].toString()),

          if (item['tracking'].toString().isNotEmpty)
            _detailRow('Tracking ID', item['tracking'].toString()),

          if (item['dispatchDate'] != null)
            _detailRow(
              'Dispatch date',
              _formatDate(item['dispatchDate'] as DateTime?),
            ),

          if (item['notes'].toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Note: ${item['notes']}',
              style: const TextStyle(
                color: AppTheme.mutedGray,
                fontSize: 12,
              ),
            ),
          ],

          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showOrderDetails(item),
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: const Text('Details'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    foregroundColor: AppTheme.darkBlue,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isDelivered
                      ? null
                      : () => _showUpdateStatusSheet(item),
                  icon: Icon(
                    isDelivered ? Icons.check : Icons.edit_outlined,
                    size: 18,
                  ),
                  label: Text(isDelivered ? 'Delivered' : 'Update'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    backgroundColor: AppTheme.darkBlue,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.green.shade100,
                    disabledForegroundColor: Colors.green.shade800,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.mutedGray,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showOrderDetails(Map<String, dynamic> item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Delivery Details',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.darkBlue,
                ),
              ),
              const SizedBox(height: 18),
              _detailRow('Order ID', item['orderId'].toString()),
              _detailRow('Entrepreneur', item['entrepreneur'].toString()),
              _detailRow('Entrepreneur ID', item['entrepreneurId'].toString()),
              _detailRow('Phone', item['phone'].toString()),
              _detailRow('Address', item['address'].toString()),
              _detailRow('Quantity', '${fmtQty(item['quantity'])} units'),
              _detailRow('Order value', fmtMoney(item['kitPrice'])),
              if (item['deliveryNote'] != null)
                _detailRow('Delivery Note', item['deliveryNote'].toString()),
              _detailRow('Status', item['status'].toString()),
              _detailRow(
                'Courier',
                item['courier'].toString().isEmpty
                    ? 'Not assigned'
                    : item['courier'].toString(),
              ),
              _detailRow(
                'Tracking ID',
                item['tracking'].toString().isEmpty
                    ? 'Not assigned'
                    : item['tracking'].toString(),
              ),
              _detailRow(
                'Dispatch date',
                _formatDate(item['dispatchDate'] as DateTime?),
              ),
              if (item['notes'].toString().isNotEmpty)
                _detailRow('Notes', item['notes'].toString()),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showUpdateStatusSheet(Map<String, dynamic> item) {
    if (item['status'] == 'Delivered') {
      showMessage(context, 'This delivery is complete (Delivery Note submitted).');
      return;
    }
    String selectedStatus = item['status'].toString();
    String courier = item['courier'].toString();
    String tracking = item['tracking'].toString();
    String notes = item['notes'].toString();
    String invoiceNo = '';
    String? attachment;
    bool saving = false;
    final hasNote = item['deliveryNote'] != null;

    final statusOptions = <String>[
      if (!hasNote) 'Pending',
      'Packed',
      'Dispatched',
      'In Transit',
      'Delivered',
      'Delivery Issue',
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.cream,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final needsCourier = selectedStatus == 'Dispatched' ||
                selectedStatus == 'In Transit' ||
                selectedStatus == 'Delivered';
            final needsNote = !hasNote && selectedStatus != 'Pending';

            Future<void> save() async {
              if (selectedStatus == 'Pending') {
                Navigator.pop(sheetContext);
                return;
              }
              if (needsCourier && (courier.trim().isEmpty || tracking.trim().isEmpty)) {
                showMessage(sheetContext, 'Enter the courier and tracking number.');
                return;
              }
              if (needsNote && (invoiceNo.trim().isEmpty || attachment == null)) {
                showMessage(sheetContext, 'Enter the invoice number and attach the invoice proof.');
                return;
              }
              setSheetState(() => saving = true);
              final remarks = LogisticsRemarks(
                status: selectedStatus,
                courier: courier.trim(),
                tracking: tracking.trim(),
                notes: notes.trim(),
              ).format();
              try {
                String dn;
                if (hasNote) {
                  dn = item['deliveryNote'].toString();
                  await RrApi.docs.updateDocument(Doctypes.deliveryNote, dn, {
                    'remarks': remarks,
                    'modified': item['modified'],
                  });
                } else {
                  final saved = await RrApi.deliveryNoteFromOrder(
                    item['salesOrder'].toString(),
                    invoiceNo: invoiceNo.trim(),
                    invoiceAttachment: attachment!,
                    remarks: remarks,
                    postingDate: today(),
                  );
                  dn = saved['name'].toString();
                }
                if (selectedStatus == 'Delivered') {
                  await RrApi.docs.submitDocument(Doctypes.deliveryNote, dn);
                }
                if (sheetContext.mounted) Navigator.pop(sheetContext);
                if (mounted) {
                  showMessage(context, '${item['orderId']} updated to $selectedStatus ($dn).');
                }
                _load();
              } catch (e) {
                if (sheetContext.mounted) setSheetState(() => saving = false);
                if (mounted) showApiError(context, e);
              }
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 20, 20, MediaQuery.of(sheetContext).viewInsets.bottom + 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Update Delivery Status',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.darkBlue,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Order ${item['orderId']}',
                        style: const TextStyle(color: AppTheme.mutedGray)),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<String>(
                      initialValue: selectedStatus,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Delivery status',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(),
                      ),
                      items: statusOptions
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: saving
                          ? null
                          : (v) {
                              if (v != null) setSheetState(() => selectedStatus = v);
                            },
                    ),
                    if (needsNote) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'A Delivery Note is created from this order.',
                        style: TextStyle(color: AppTheme.mutedGray, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        initialValue: invoiceNo,
                        decoration: const InputDecoration(
                          labelText: 'Invoice number',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => invoiceNo = v,
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: saving
                            ? null
                            : () async {
                                final url = await pickAndUploadFile(sheetContext);
                                if (url != null) setSheetState(() => attachment = url);
                              },
                        icon: Icon(attachment == null
                            ? Icons.attach_file
                            : Icons.check_circle, color: attachment == null ? null : Colors.green),
                        label: Text(attachment == null
                            ? 'Attach invoice proof'
                            : attachment!.split('/').last),
                      ),
                    ],
                    if (needsCourier) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: courier,
                        decoration: const InputDecoration(
                          labelText: 'Courier / delivery partner',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => courier = v,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: tracking,
                        decoration: const InputDecoration(
                          labelText: 'Tracking number',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => tracking = v,
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: notes,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Delivery notes / issue details',
                        hintText: 'Optional',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => notes = v,
                    ),
                    if (selectedStatus == 'Delivered') ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Delivered submits the Delivery Note and moves the stock.',
                        style: TextStyle(color: AppTheme.mutedGray, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: saving ? null : save,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(saving ? 'Saving...' : 'Save Status'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
