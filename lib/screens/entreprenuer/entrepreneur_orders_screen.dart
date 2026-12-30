import 'package:flutter/material.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/delivery_service.dart';
import 'package:rr_enterprises/services/entrepreneur_service.dart';

class EntrepreneurOrdersScreen extends StatefulWidget {
  const EntrepreneurOrdersScreen({super.key});

  @override
  State<EntrepreneurOrdersScreen> createState() =>
      _EntrepreneurOrdersScreenState();
}

class _EntrepreneurOrdersScreenState extends State<EntrepreneurOrdersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = 'All';

  /// Her Sales Orders. Pending = draft (waiting for RR to confirm),
  /// Processing = confirmed / packed, Shipped = dispatched, Delivered =
  /// Delivery Note submitted (she confirmed receipt).
  List<Map<String, dynamic>> _orders = [];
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
      final data = await EntrepreneurService.load();
      final docs = await RrApi.documents(Doctypes.salesOrder, data.orders);
      if (!mounted) return;
      setState(() {
        _orders = docs.map((o) {
          final delivery = data.deliveryFor(str(o['name']));
          final docstatus = toInt(o['docstatus']);
          final stage = delivery?.stage;
          final String status;
          if (docstatus == 2) {
            status = 'Cancelled';
          } else if (docstatus == 0) {
            status = 'Pending';
          } else if (stage == DeliveryStage.delivered || toNum(o['per_delivered']) >= 100) {
            status = 'Delivered';
          } else if (stage == null ||
              stage == DeliveryStage.orderPlaced ||
              stage == DeliveryStage.packed) {
            status = 'Processing';
          } else {
            status = 'Shipped';
          }
          final items = (o['items'] as List? ?? const []).whereType<Map>();
          return <String, dynamic>{
            'id': str(o['name']),
            'date': fmtDate(o['transaction_date']),
            'kits': fmtQty(o['total_qty']),
            'amount': fmtMoney(o['grand_total']),
            'status': status,
            'payment': toNum(o['per_billed']) >= 100
                ? 'Billed'
                : toNum(o['per_billed']) > 0
                    ? 'Partly billed'
                    : 'Not billed yet',
            'note': delivery == null
                ? (docstatus == 0 ? 'Waiting for order confirmation.' : str(o['status']))
                : '${delivery.stage}${delivery.info.courier.isEmpty ? '' : ' • ${delivery.info.courier} ${delivery.info.tracking}'}',
            'items': items
                .map((i) => '${str(i['item_name'], str(i['item_code']))} × ${fmtQty(i['qty'])}')
                .join('\n'),
            'docstatus': docstatus,
            'delivery': delivery,
          };
        }).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmReceipt(Map<String, dynamic> order) async {
    final delivery = order['delivery'] as DeliveryRecord;
    final ok = await confirmAction(
      context,
      title: 'Confirm receipt',
      message: 'Confirm that you received order ${order['id']}?',
      confirm: 'I received it',
    );
    if (!ok || !mounted) return;
    final done = await runWithProgress(context, () async {
      await delivery.confirmDelivered();
      return true;
    }, success: 'Thank you! ${order['id']} marked as delivered.');
    if (done != null) _load();
  }

  Future<void> _deleteDraft(Map<String, dynamic> order) async {
    final ok = await confirmAction(
      context,
      title: 'Cancel request',
      message: 'Delete pending order ${order['id']}?',
      confirm: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final done = await runWithProgress(context, () async {
      await RrApi.docs.deleteDocument(Doctypes.salesOrder, order['id'].toString());
      return true;
    }, success: '${order['id']} deleted.');
    if (done != null) _load();
  }

  final List<String> _filters = [
    'All',
    'Pending',
    'Processing',
    'Shipped',
    'Delivered',
    'Cancelled',
  ];

  List<Map<String, dynamic>> get _filteredOrders {
    final query = _searchController.text.trim().toLowerCase();
    return _orders.where((order) {
      final matchesSearch = order['id'].toString().toLowerCase().contains(query);
      final matchesFilter =
          _selectedFilter == 'All' || order['status'] == _selectedFilter;
      return matchesSearch && matchesFilter;
    }).toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final orders = _filteredOrders;
    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: AppTheme.white,
        elevation: 0,
        title: const Text('My Orders',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Order History',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: AppTheme.darkBlue,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Track your kit orders and check their latest status.',
              style: TextStyle(color: AppTheme.mutedGray, fontSize: 13),
            ),
            const SizedBox(height: 18),
            _buildSummary(),
            const SizedBox(height: 18),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search by order ID',
                prefixIcon: const Icon(Icons.search, color: AppTheme.primaryBlue),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close),
                      ),
                filled: true,
                fillColor: AppTheme.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE0E5ED)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE0E5ED)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: AppTheme.primaryBlue, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _buildFilters(),
            const SizedBox(height: 14),
            if (_loading || _error != null)
              ApiStateView(
                loading: _loading,
                error: _error,
                onRetry: _load,
                child: const SizedBox.shrink(),
              )
            else if (orders.isEmpty)
              _buildEmptyState()
            else
              ...orders.map((order) => Padding(
                    padding: const EdgeInsets.only(bottom: 11),
                    child: _buildOrderCard(order),
                  )),
            const SizedBox(height: 20),
            _buildDemoNotice(),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildSummary() {
    final total = _orders.length;
    final active = _orders
        .where((o) => ['Pending', 'Processing', 'Shipped'].contains(o['status']))
        .length;
    final delivered = _orders.where((o) => o['status'] == 'Delivered').length;
    return Row(
      children: [
        Expanded(
          child: _summaryCard('Total Orders', '$total',
              Icons.receipt_long_outlined, AppTheme.primaryBlue),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryCard('In Progress', '$active',
              Icons.local_shipping_outlined, AppTheme.gold),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryCard('Delivered', '$delivered',
              Icons.task_alt, AppTheme.navyBlue),
        ),
      ],
    );
  }

  Widget _summaryCard(String title, String value, IconData icon, Color accent) {
    return Container(
      constraints: const BoxConstraints(minHeight: 105),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE3E8EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 21),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(
            color: AppTheme.darkBlue, fontSize: 20, fontWeight: FontWeight.w800,
          )),
          const SizedBox(height: 2),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.mutedGray, fontSize: 10,
                fontWeight: FontWeight.w600,
              )),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _filters.map((filter) {
          final selected = _selectedFilter == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(filter),
              selected: selected,
              onSelected: (_) => setState(() => _selectedFilter = filter),
              selectedColor: AppTheme.primaryBlue,
              backgroundColor: AppTheme.white,
              labelStyle: TextStyle(
                color: selected ? AppTheme.white : AppTheme.darkBlue,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              side: BorderSide(
                color: selected ? AppTheme.primaryBlue : AppTheme.gold,
              ),
              showCheckmark: false,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    return Material(
      color: AppTheme.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _showOrderDetails(order),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE3E8EF)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 39,
                    height: 39,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryBlue.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.receipt_long_outlined,
                        color: AppTheme.primaryBlue),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(order['id'].toString(), style: const TextStyle(
                          color: AppTheme.darkBlue, fontWeight: FontWeight.w800,
                          fontSize: 14,
                        )),
                        const SizedBox(height: 3),
                        Text(order['date'].toString(), style: const TextStyle(
                          color: AppTheme.mutedGray, fontSize: 11,
                        )),
                      ],
                    ),
                  ),
                  _statusBadge(order['status'].toString()),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, color: Color(0xFFE9EDF2)),
              ),
              Row(
                children: [
                  const Icon(Icons.inventory_2_outlined,
                      color: AppTheme.mutedGray, size: 17),
                  const SizedBox(width: 6),
                  Text('${order['kits']} units',
                      style: const TextStyle(
                          color: AppTheme.mutedGray, fontSize: 12)),
                  const Spacer(),
                  Text('${order['amount']}', style: const TextStyle(
                    color: AppTheme.darkBlue, fontSize: 16,
                    fontWeight: FontWeight.w800,
                  )),
                  const SizedBox(width: 5),
                  const Icon(Icons.chevron_right,
                      color: AppTheme.gold, size: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusBadge(String status) {
    late Color color;
    switch (status) {
      case 'Pending':
        color = const Color(0xFFB7791F);
        break;
      case 'Processing':
        color = AppTheme.primaryBlue;
        break;
      case 'Shipped':
        color = const Color(0xFF2876A8);
        break;
      case 'Delivered':
        color = const Color(0xFF23845B);
        break;
      case 'Cancelled':
        color = const Color(0xFFC44545);
        break;
      default:
        color = AppTheme.mutedGray;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(status, style: TextStyle(
        color: color, fontSize: 10, fontWeight: FontWeight.w700,
      )),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 20),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E8EF)),
      ),
      child: const Column(
        children: [
          Icon(Icons.inbox_outlined, size: 45, color: AppTheme.mutedGray),
          SizedBox(height: 10),
          Text('No orders found', style: TextStyle(
            color: AppTheme.darkBlue, fontWeight: FontWeight.w700, fontSize: 16,
          )),
          SizedBox(height: 5),
          Text('Try another order ID or status filter.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.mutedGray, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildDemoNotice() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.lightGold.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.70)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: AppTheme.darkBlue, size: 18),
          SizedBox(width: 8),
          Expanded(child: Text(
            'Live orders from RR Enterprises. When an order is dispatched, '
            'open it and tap "I received it" to confirm delivery.',
            style: TextStyle(color: AppTheme.darkBlue, fontSize: 11, height: 1.4),
          )),
        ],
      ),
    );
  }

  void _showOrderDetails(Map<String, dynamic> order) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.78,
        ),
        decoration: const BoxDecoration(
          color: AppTheme.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(
                width: 42, height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              )),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(child: Text('Order Details', style: TextStyle(
                    color: AppTheme.darkBlue, fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ))),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(order['id'].toString(), style: const TextStyle(
                color: AppTheme.primaryBlue, fontWeight: FontWeight.w700,
              )),
              const SizedBox(height: 13),
              _statusBadge(order['status'].toString()),
              const SizedBox(height: 20),
              _detailRow('Order date', order['date'].toString()),
              _detailRow('Items', order['items'].toString()),
              _detailRow('Quantity', '${order['kits']} units'),
              _detailRow('Payment status', order['payment'].toString()),
              _detailRow('Order update', order['note'].toString()),
              const Divider(height: 28),
              Row(
                children: [
                  const Expanded(child: Text('Total Amount', style: TextStyle(
                    color: AppTheme.darkBlue, fontWeight: FontWeight.w700,
                  ))),
                  Text('${order['amount']}', style: const TextStyle(
                    color: AppTheme.primaryBlue, fontSize: 21,
                    fontWeight: FontWeight.w800,
                  )),
                ],
              ),
              if (order['delivery'] != null &&
                  const [DeliveryStage.dispatched, DeliveryStage.inTransit, DeliveryStage.awaiting]
                      .contains((order['delivery'] as DeliveryRecord).stage)) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _confirmReceipt(order);
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('I received it'),
                  ),
                ),
              ],
              if (order['docstatus'] == 0) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _deleteDraft(order);
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Cancel this request'),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'For order changes or assistance, please contact the RR '
                'Enterprises team.',
                style: TextStyle(
                  color: AppTheme.mutedGray, fontSize: 12, height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: const TextStyle(
            color: AppTheme.mutedGray, fontSize: 12,
          ))),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.end,
              style: const TextStyle(
                color: AppTheme.darkBlue, fontSize: 12,
                fontWeight: FontWeight.w600,
              ))),
        ],
      ),
    );
  }
}
