
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/dashboard_api_service.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _period = 'This Month';
  String _reportType = 'Overview';

  static const List<int> _kitPrices = [1000, 2000, 5000, 10000];
  static const double _lowStockThreshold = 10;

  /// Kit slabs: units = KIT-<price> items on submitted Sales Invoices.
  List<Map<String, dynamic>> _salesData = [
    for (final p in _kitPrices) {'price': p, 'orders': 0, 'units': 0},
  ];
  List<Map<String, dynamic>> _inventoryData = [];
  List<Map<String, dynamic>> _deliveryData = [];
  List<Map<String, dynamic>> _entrepreneurData = [];
  num _invoiceTotal = 0;
  int _orderCount = 0;

  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// First day of the selected period, or null for All Time.
  String? get _fromDate {
    final now = DateTime.now();
    switch (_period) {
      case 'Today':
        return apiDate(now);
      case 'This Week':
        return apiDate(now.subtract(Duration(days: now.weekday - 1)));
      case 'This Month':
        return apiDate(DateTime(now.year, now.month));
      default:
        return null;
    }
  }

  void _setPeriod(String period) {
    setState(() => _period = period);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final from = _fromDate;
    List<List<dynamic>> since(String field) => [
          if (from != null) [field, '>=', from],
        ];
    try {
      final kitCodes = [for (final p in _kitPrices) 'KIT-$p'];
      final results = await Future.wait<Object>([
        RrApi.all(Doctypes.salesInvoice, filters: [
          ['docstatus', '=', 1],
          ...since('posting_date'),
        ]),
        RrApi.all(Doctypes.salesOrder, filters: [
          ['docstatus', '=', 1],
          ...since('transaction_date'),
        ]),
        RrApi.all(Doctypes.salesInvoice, filters: [
          ['docstatus', '=', 1],
          ['items', 'item_code', 'in', kitCodes],
          ...since('posting_date'),
        ]),
        RrApi.all(Doctypes.item, filters: {'disabled': 0}),
        RrApi.stockByItem(),
        RrApi.all(Doctypes.deliveryNote, filters: [
          ['docstatus', '<', 2],
          ...since('posting_date'),
        ]),
        RrApi.docs.count(Doctypes.salesOrder, filters: [
          ['docstatus', '=', 1],
          ['per_delivered', '<', 100],
        ]),
        RrApi.entrepreneurs(),
      ]);
      final invoices = results[0] as List<Map<String, dynamic>>;
      final orders = results[1] as List<Map<String, dynamic>>;
      final kitInvoices = await RrApi.documents(
          Doctypes.salesInvoice, results[2] as List<Map<String, dynamic>>);
      final items = results[3] as List<Map<String, dynamic>>;
      final stock = results[4] as Map<String, num>;
      final notes = await RrApi.documents(
          Doctypes.deliveryNote, results[5] as List<Map<String, dynamic>>);
      final pending = results[6] as int;
      final entrepreneurs = results[7] as List<Map<String, dynamic>>;

      final slabs = {
        for (final p in _kitPrices) p: <String, dynamic>{'price': p, 'orders': 0, 'units': 0},
      };
      for (final inv in kitInvoices) {
        final counted = <int>{};
        for (final row in (inv['items'] as List? ?? const []).whereType<Map>()) {
          final code = str(row['item_code']);
          if (!code.startsWith('KIT-')) continue;
          final price = int.tryParse(code.substring(4));
          final slab = slabs[price];
          if (slab == null) continue;
          slab['units'] = (slab['units'] as int) + toInt(row['qty']);
          if (counted.add(price!)) slab['orders'] = (slab['orders'] as int) + 1;
        }
      }

      final deliveryCounts = <String, int>{
        'Pending': pending,
        'Packed': 0,
        'Dispatched': 0,
        'In Transit': 0,
        'Delivered': 0,
        'Delivery Issue': 0,
      };
      for (final dn in notes) {
        final status = toInt(dn['docstatus']) == 1
            ? 'Delivered'
            : LogisticsRemarks.parse(dn['remarks']).status;
        final key = deliveryCounts.containsKey(status) && status != 'Pending' ? status : 'Packed';
        deliveryCounts[key] = deliveryCounts[key]! + 1;
      }

      final top = entrepreneurs.map((e) {
        final customer = str(e['customer']);
        final mine = orders.where((o) => customer.isNotEmpty && o['customer'] == customer);
        return <String, dynamic>{
          'name': str(e['full_name'], str(e['name'])),
          'id': str(e['name']),
          'orders': mine.length,
          'sales': mine.fold<num>(0, (s, o) => s + toNum(o['grand_total'])),
        };
      }).toList()
        ..sort((a, b) => (b['sales'] as num).compareTo(a['sales'] as num));

      if (!mounted) return;
      setState(() {
        _salesData = slabs.values.toList();
        _invoiceTotal = invoices.fold<num>(0, (s, i) => s + toNum(i['grand_total']));
        _orderCount = orders.length;
        _inventoryData = items
            .map((i) => <String, dynamic>{
                  'name': str(i['item_name'], i['name'].toString()),
                  'unit': str(i['stock_uom']),
                  'stock': (stock[i['name']] ?? 0).toDouble(),
                  'threshold': _lowStockThreshold,
                })
            .toList();
        _deliveryData = [
          for (final e in deliveryCounts.entries) {'status': e.key, 'count': e.value},
        ];
        _entrepreneurData = top;
      });
      // Keep the summary endpoint warm for the header (same numbers as the
      // admin dashboard); failures here are not shown.
      DashboardApiService.instance.fetchSummary().catchError((_) => <String, dynamic>{});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _totalOrders => _orderCount;

  int get _totalKits =>
      _salesData.fold<int>(0, (sum, item) => sum + (item['units'] as int));

  num get _totalSales => _invoiceTotal;

  int get _lowStockCount => _inventoryData.where((item) {
        return (item['stock'] as num) <= (item['threshold'] as num);
      }).length;

  int get _totalDeliveries =>
      _deliveryData.fold<int>(0, (sum, item) => sum + (item['count'] as int));

  int get _deliveredCount => _deliveryData.isEmpty
      ? 0
      : _deliveryData.firstWhere((item) => item['status'] == 'Delivered')['count'] as int;

  int get _pendingDeliveries => _deliveryData
      .where((item) => item['status'] == 'Pending' || item['status'] == 'Packed')
      .fold<int>(0, (sum, item) => sum + (item['count'] as int));

  String _money(num amount) {
    if (amount >= 100000) {
      return '₹${(amount / 100000).toStringAsFixed(2)}L';
    }
    if (amount >= 1000) {
      return '₹${(amount / 1000).toStringAsFixed(1)}K';
    }
    return '₹${amount.toStringAsFixed(0)}';
  }

  String _number(num value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
  }

  Color _deliveryColor(String status) {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        title: const Text(
          'Reports',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Report information',
            onPressed: _showReportInfo,
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildReportHeader(),
          const SizedBox(height: 20),
          _buildPeriodSelector(),
          const SizedBox(height: 16),
          _buildReportTypeSelector(),
          const SizedBox(height: 20),
          if (_loading || _error != null)
            ApiStateView(
              loading: _loading,
              error: _error,
              onRetry: _load,
              child: const SizedBox.shrink(),
            )
          else if (_reportType == 'Overview') ...[
            _buildOverview(),
          ] else if (_reportType == 'Sales') ...[
            _buildSalesReport(),
          ] else if (_reportType == 'Inventory') ...[
            _buildInventoryReport(),
          ] else ...[
            _buildDeliveryReport(),
          ],
          const SizedBox(height: 18),
          _buildDemoNotice(),
          const SizedBox(height: 12),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 4,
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

  Widget _buildReportHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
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
            Icons.bar_chart_rounded,
            color: Colors.white,
            size: 36,
          ),
          SizedBox(height: 12),
          Text(
            'Business Reports',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Review sales, inventory and delivery performance.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Report period',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppTheme.darkBlue,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ['Today', 'This Week', 'This Month', 'All Time']
              .map((period) {
            final selected = _period == period;
            return ChoiceChip(
              label: Text(period),
              selected: selected,
              showCheckmark: false,
              selectedColor: AppTheme.darkBlue,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppTheme.darkBlue,
                fontSize: 12,
              ),
              onSelected: (_) => _setPeriod(period),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildReportTypeSelector() {
    const types = ['Overview', 'Sales', 'Inventory', 'Delivery'];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: types.map((type) {
          final selected = _reportType == type;
          final icon = switch (type) {
            'Sales' => Icons.currency_rupee,
            'Inventory' => Icons.inventory_2_outlined,
            'Delivery' => Icons.local_shipping_outlined,
            _ => Icons.dashboard_outlined,
          };

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: Icon(
                icon,
                size: 17,
                color: selected ? Colors.white : AppTheme.darkBlue,
              ),
              label: Text(type),
              selected: selected,
              showCheckmark: false,
              selectedColor: AppTheme.primaryBlue,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppTheme.darkBlue,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => setState(() => _reportType = type),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Business Overview'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.22,
          children: [
            _metricCard(
              'Total sales',
              _money(_totalSales),
              Icons.currency_rupee,
              AppTheme.primaryBlue,
            ),
            _metricCard(
              'Orders',
              '$_totalOrders',
              Icons.receipt_long_outlined,
              Colors.indigo,
            ),
            _metricCard(
              'Kits sold',
              '$_totalKits',
              Icons.inventory_2_outlined,
              Colors.green,
            ),
            _metricCard(
              'Low-stock items',
              '$_lowStockCount',
              Icons.warning_amber_outlined,
              Colors.orange,
            ),
          ],
        ),
        const SizedBox(height: 24),
        _sectionTitle('Sales by Kit Price'),
        const SizedBox(height: 12),
        _buildSalesChart(),
        const SizedBox(height: 24),
        _sectionTitle('Delivery Summary'),
        const SizedBox(height: 12),
        _buildDeliverySummary(),
        const SizedBox(height: 24),
        _sectionTitle('Top Entrepreneurs'),
        const SizedBox(height: 12),
        ..._entrepreneurData.take(5).map(_entrepreneurCard),
      ],
    );
  }

  Widget _buildSalesReport() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Sales Report'),
        const SizedBox(height: 6),
        Text(
          'Sales by kit price for $_period',
          style: const TextStyle(color: AppTheme.mutedGray),
        ),
        const SizedBox(height: 16),
        _metricCard(
          'Total sales (invoiced)',
          _money(_totalSales),
          Icons.currency_rupee,
          AppTheme.primaryBlue,
        ),
        const SizedBox(height: 12),
        _metricCard(
          'Kits sold',
          '$_totalKits',
          Icons.inventory_2_outlined,
          Colors.green,
        ),
        const SizedBox(height: 24),
        _buildSalesChart(),
        const SizedBox(height: 24),
        _sectionTitle('Kit Price Breakdown'),
        const SizedBox(height: 12),
        ..._salesData.map(_kitSalesCard),
      ],
    );
  }

  Widget _buildSalesChart() {
    final maxSales = _salesData
        .map((item) => (item['price'] as int) * (item['units'] as int))
        .fold<int>(0, (a, b) => a > b ? a : b);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sales value by kit slab',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
          ..._salesData.map((item) {
            final sales =
                (item['price'] as int) * (item['units'] as int);
            final fraction =
                maxSales == 0 ? 0.0 : sales / maxSales;

            return Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Kit ${_money(item['price'] as int)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Text(
                        _money(sales),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: LinearProgressIndicator(
                      value: fraction,
                      minHeight: 10,
                      backgroundColor: const Color(0xFFE7ECF2),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppTheme.primaryBlue,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item['units']} kits sold',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.mutedGray,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _kitSalesCard(Map<String, dynamic> item) {
    final price = item['price'] as int;
    final units = item['units'] as int;
    final sales = price * units;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.primaryBlue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              color: AppTheme.darkBlue,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_money(price)} Kit',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '$units kits sold',
                  style: const TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Text(
            _money(sales),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.darkBlue,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInventoryReport() {
    final totalProducts = _inventoryData.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Inventory Report'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                'Products',
                '$totalProducts',
                Icons.inventory_2_outlined,
                AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _metricCard(
                'Low stock',
                '$_lowStockCount',
                Icons.warning_amber_outlined,
                Colors.orange,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _sectionTitle('Product Stock Levels'),
        const SizedBox(height: 12),
        ..._inventoryData.map(_inventoryCard),
      ],
    );
  }

  Widget _inventoryCard(Map<String, dynamic> item) {
    final stock = (item['stock'] as num).toDouble();
    final threshold = (item['threshold'] as num).toDouble();
    final lowStock = stock <= threshold;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item['name'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Icon(
                lowStock ? Icons.warning_amber : Icons.check_circle_outline,
                size: 19,
                color: lowStock ? Colors.orange : Colors.green,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: _smallMetric(
                  'Current stock',
                  '${_number(stock)} ${item['unit']}',
                ),
              ),
              Expanded(
                child: _smallMetric(
                  'Threshold',
                  '${_number(threshold)} ${item['unit']}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
            decoration: BoxDecoration(
              color: (lowStock ? Colors.orange : Colors.green)
                  .withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              lowStock ? 'Replenishment may be needed' : 'Stock level healthy',
              style: TextStyle(
                color: lowStock ? Colors.orange.shade900 : Colors.green.shade800,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryReport() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Delivery Report'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                'All deliveries',
                '$_totalDeliveries',
                Icons.local_shipping_outlined,
                AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _metricCard(
                'Delivered',
                '$_deliveredCount',
                Icons.check_circle_outline,
                Colors.green,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _metricCard(
          'Awaiting processing',
          '$_pendingDeliveries',
          Icons.hourglass_empty,
          Colors.orange,
        ),
        const SizedBox(height: 24),
        _sectionTitle('Orders by Delivery Status'),
        const SizedBox(height: 12),
        ..._deliveryData.map(_deliveryStatusCard),
      ],
    );
  }

  Widget _buildDeliverySummary() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: _deliveryData.map((item) {
          final count = item['count'] as int;
          final total = _totalDeliveries;
          final fraction = total == 0 ? 0.0 : count / total;
          final color = _deliveryColor(item['status'].toString());

          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    item['status'].toString(),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: fraction,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFE7ECF2),
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 22,
                  child: Text(
                    '$count',
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _deliveryStatusCard(Map<String, dynamic> item) {
    final status = item['status'].toString();
    final count = item['count'] as int;
    final color = _deliveryColor(status);
    final fraction = _totalDeliveries == 0 ? 0.0 : count / _totalDeliveries;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 12, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  status,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '$count orders',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              backgroundColor: const Color(0xFFE7ECF2),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${(fraction * 100).toStringAsFixed(1)}% of demo deliveries',
              style: const TextStyle(
                color: AppTheme.mutedGray,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entrepreneurCard(Map<String, dynamic> item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppTheme.primaryBlue.withValues(alpha: 0.12),
            child: Text(
              item['name'].toString().substring(0, 1),
              style: const TextStyle(
                color: AppTheme.darkBlue,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['name'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item['id']} • ${item['orders']} orders',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedGray,
                  ),
                ),
              ],
            ),
          ),
          Text(
            _money(item['sales'] as num),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.darkBlue,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      constraints: const BoxConstraints(minHeight: 112),
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 23),
          const SizedBox(height: 12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppTheme.darkBlue,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.mutedGray,
            ),
          ),
        ],
      ),
    );
  }

  Widget _smallMetric(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppTheme.mutedGray,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppTheme.darkBlue,
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE0E5ED)),
    );
  }

  Widget _buildDemoNotice() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        border: Border.all(color: Colors.orange.shade200),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: Colors.orange.shade900),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Live from the ERP: sales = submitted Sales Invoices, orders = '
              'submitted Sales Orders, kits = KIT-<price> items invoiced, in the selected period.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  void _showReportInfo() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('About Reports'),
          content: const Text(
          'Figures come from the RR Enterprises ERP for the selected period. '
          'Inventory is current stock on hand (low stock = 10 or fewer). '
          'Deliveries count open Sales Orders and Delivery Notes.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}
