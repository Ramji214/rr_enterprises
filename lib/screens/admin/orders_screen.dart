import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/widgets/transaction_form.dart';


class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _selectedFilter = 'All';

  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  Object? _error;

  // Sales Order statuses on the server.
  final List<String> _filters = [
    'All',
    'Draft',
    'To Bill',
    'Completed',
    'Cancelled',
  ];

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
      final rows = await RrApi.all(
        Doctypes.salesOrder,
        sortBy: 'transaction_date',
        sortOrder: 'desc',
      );
      if (!mounted) return;
      setState(() => _orders = rows.map(_fromRow).toList());
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static Map<String, dynamic> _fromRow(Map<String, dynamic> r) => {
        'id': str(r['name']),
        'entrepreneur': str(r['customer'], '-'),
        'entrepreneurId': str(r['customer'], '-'),
        'date': fmtDate(r['transaction_date']),
        'deliveryDate': fmtDate(r['delivery_date']),
        'amount': fmtMoney(r['grand_total']),
        'status': str(r['status'], 'Draft'),
      };

  List<Map<String, dynamic>> get _filteredOrders {
    final query = _searchController.text.trim().toLowerCase();

    return _orders.where((order) {
      final matchesSearch =
          order['id'].toString().toLowerCase().contains(query) ||
          order['entrepreneur'].toString().toLowerCase().contains(query);

      final matchesFilter =
          _selectedFilter == 'All' || order['status'] == _selectedFilter;

      return matchesSearch && matchesFilter;
    }).toList();
  }

  Future<void> _createOrder() async {
    final saved = await showTransactionForm(context, spec: TransactionSpec.salesOrder);
    if (saved != null && mounted) {
      showMessage(context, 'Order ${saved['name']} created as Draft');
      _load();
    }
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
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Orders Management',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 19),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createOrder,
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('New Order'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'All Orders',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Color(0xFF17171A),
              ),
            ),
            const SizedBox(height: 14),

            _buildSearchField(),
            const SizedBox(height: 12),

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
              ...orders.map(
                (order) => Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: _buildOrderCard(order),
                ),
              ),

            const SizedBox(height: 80),
          ],
        ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 2,
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.primaryBlue.withValues(alpha: 0.15),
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
              context.go('/admin/replenishments');
              break;
            case 4:
              context.go('/admin');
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
            icon: Icon(Icons.sync_outlined),
            selectedIcon: Icon(Icons.sync),
            label: 'Requests',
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

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Search order ID or entrepreneur',
        hintStyle: const TextStyle(fontSize: 13),
        prefixIcon: const Icon(Icons.search, color: AppTheme.primaryBlue),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.close),
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E5ED)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E5ED)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppTheme.primaryBlue),
        ),
      ),
    );
  }

  Widget _buildFilters() {
    int countFor(String status) {
      if (status == 'All') return _orders.length;
      return _orders.where((order) => order['status'] == status).length;
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _filters.map((filter) {
          final selected = _selectedFilter == filter;
          final count = countFor(filter);

          return Padding(
            padding: const EdgeInsets.only(right: 7),
            child: ChoiceChip(
              label: Text('$filter ($count)'),
              selected: selected,
              onSelected: (_) {
                setState(() {
                  _selectedFilter = filter;
                });
              },
              selectedColor: AppTheme.darkBlue,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? Colors.white : const Color(0xFF555555),
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              side: BorderSide(
                color: selected ? AppTheme.darkBlue : const Color(0xFFE0E5ED),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    return InkWell(
      onTap: () => _showOrderDetails(order),
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xFFE8ECF3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryBlue.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.receipt_long_outlined,
                    color: AppTheme.primaryBlue,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        order['id'].toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: AppTheme.darkBlue,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        order['entrepreneur'].toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF707070),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                _statusBadge(order['status'].toString()),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 12,
                  color: Color(0xFF707070),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    order['date'].toString(),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF707070),
                    ),
                  ),
                ),
                Text(
                  'Delivery ${order['deliveryDate']}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF555555),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  order['amount'].toString(),
                  style: const TextStyle(
                    color: Color(0xFF17171A),
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 5),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: AppTheme.primaryBlue,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusBadge(String status) {
    Color color;

    switch (status) {
      case 'Draft':
        color = Colors.orange;
        break;
      case 'To Bill':
      case 'To Deliver and Bill':
      case 'To Deliver':
        color = Colors.blue;
        break;
      case 'Completed':
        color = Colors.green;
        break;
      case 'Cancelled':
        color = Colors.red;
        break;
      default:
        color = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE8ECF3)),
      ),
      child: const Column(
        children: [
          Icon(Icons.inbox_outlined, size: 48, color: Color(0xFF9AA4B2)),
          SizedBox(height: 12),
          Text(
            'No orders found',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 5),
          Text(
            'Try another search or status filter.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF707070), fontSize: 13),
          ),
        ],
      ),
    );
  }

  Future<void> _showOrderDetails(Map<String, dynamic> order) async {
    final changed = await showDocumentSheet(
      context,
      doctype: Doctypes.salesOrder,
      name: order['id'].toString(),
      editSpec: TransactionSpec.salesOrder,
      headerFields: const [
        'customer',
        'transaction_date',
        'delivery_date',
        'set_warehouse',
        'per_billed',
        'per_delivered',
        'remarks',
      ],
      submitLabel: 'Confirm order',
      cancelLabel: 'Cancel order',
    );
    if (changed == true) _load();
  }
}
