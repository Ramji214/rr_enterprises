
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/widgets/transaction_form.dart';

class StockManagementScreen extends StatefulWidget {
  const StockManagementScreen({super.key});

  @override
  State<StockManagementScreen> createState() =>
      _StockManagementScreenState();
}

class _StockManagementScreenState extends State<StockManagementScreen> {
  /// Items at or below this quantity count as low stock.
  static const double _lowStockThreshold = 10;

  /// Items with their stock on hand (summed from Bin).
  List<Map<String, dynamic>> _products = [];

  /// Latest Stock Ledger Entries, newest first.
  List<Map<String, dynamic>> _movements = [];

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
      final results = await Future.wait<Object>([
        RrApi.all(Doctypes.item, sortBy: 'item_name', sortOrder: 'asc'),
        RrApi.stockByItem(),
        RrApi.all(Doctypes.stockLedgerEntry,
            sortBy: 'posting_date', sortOrder: 'desc', limit: 100),
      ]);
      final items = results[0] as List<Map<String, dynamic>>;
      final stock = results[1] as Map<String, num>;
      final ledger = results[2] as List<Map<String, dynamic>>;
      final names = {
        for (final i in items) i['name'].toString(): str(i['item_name'], i['name'].toString()),
      };
      final units = {
        for (final i in items) i['name'].toString(): str(i['stock_uom']),
      };
      if (!mounted) return;
      setState(() {
        _products = items.map((i) {
          final code = i['name'].toString();
          return <String, dynamic>{
            'code': code,
            'name': names[code],
            'unit': units[code],
            'stock': (stock[code] ?? 0).toDouble(),
            'threshold': _lowStockThreshold,
          };
        }).toList();
        _movements = ledger.map((m) {
          final code = str(m['item_code']);
          final qty = toNum(m['actual_qty']).toDouble();
          return <String, dynamic>{
            'product': names[code] ?? code,
            'type': qty >= 0 ? 'Incoming' : 'Outgoing',
            'quantity': qty.abs(),
            'unit': units[code] ?? '',
            'reference': '${str(m['voucher_no'])} • ${str(m['warehouse'])}',
            'date': DateTime.tryParse(str(m['posting_date'])) ?? DateTime.now(),
          };
        }).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _filter = 'All';
  String _search = '';

  List<Map<String, dynamic>> get _visibleProducts {
    return _products.where((product) {
      final name = product['name'].toString().toLowerCase();
      final code = product['code'].toString().toLowerCase();
      final query = _search.toLowerCase();

      final matchesSearch =
          name.contains(query) || code.contains(query);

      final lowStock =
          (product['stock'] as num) <=
          (product['threshold'] as num);

      final matchesFilter = switch (_filter) {
        'Low stock' => lowStock,
        'Healthy' => !lowStock,
        _ => true,
      };

      return matchesSearch && matchesFilter;
    }).toList();
  }

  int get _lowStockCount => _products.where((product) {
        return (product['stock'] as num) <=
            (product['threshold'] as num);
      }).length;

  String _formatNumber(num value) {
    return value == value.toInt()
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final visibleProducts = _visibleProducts;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        title: const Text(
          'Stock Management',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Add incoming stock',
            onPressed: () => _showAddStockSheet(),
            icon: const Icon(Icons.add_box_outlined),
          ),
        ],
      ),

      body: SafeArea(
        child: _loading || _error != null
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
            // Summary cards
            Row(
              children: [
                Expanded(
                  child: _summaryCard(
                    'Products',
                    '${_products.length}',
                    Icons.inventory_2_outlined,
                    AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _summaryCard(
                    'Low stock',
                    '$_lowStockCount',
                    Icons.warning_amber_outlined,
                    Colors.orange,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _summaryCard(
                    'Movements',
                    '${_movements.length}',
                    Icons.swap_vert_circle_outlined,
                    Colors.green,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _summaryCard(
                    'Stock items',
                    '${_products.length}',
                    Icons.category_outlined,
                    AppTheme.darkBlue,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Low stock alert
            if (_lowStockCount > 0)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  border: Border.all(color: Colors.orange.shade200),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.orange.shade800,
                      size: 26,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Low-stock alert',
                            style: TextStyle(
                              color: Colors.orange.shade900,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$_lowStockCount product(s) are at or below their stock threshold.',
                            style: TextStyle(
                              color: Colors.orange.shade900,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 24),

            // Product stock list
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Current Stock',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.darkBlue,
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => _showAddStockSheet(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add Stock'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: AppTheme.darkBlue,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            TextField(
              onChanged: (value) => setState(() => _search = value),
              decoration: InputDecoration(
                hintText: 'Search product or code',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 12),

            Wrap(
              spacing: 8,
              children: ['All', 'Low stock', 'Healthy'].map((filter) {
                final selected = _filter == filter;

                return ChoiceChip(
                  label: Text(filter),
                  selected: selected,
                  selectedColor: AppTheme.primaryBlue,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppTheme.darkBlue,
                  ),
                  onSelected: (_) => setState(() => _filter = filter),
                );
              }).toList(),
            ),

            const SizedBox(height: 12),

            if (visibleProducts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('No products found.')),
              )
            else
              ...visibleProducts.map(_productCard),

            const SizedBox(height: 24),

            // Movement history
            const Text(
              'Stock Movement History',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.darkBlue,
              ),
            ),

            const SizedBox(height: 6),

            const Text(
              'Recent incoming stock and stock deductions.',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.mutedGray,
              ),
            ),

            const SizedBox(height: 12),

            if (_movements.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('No stock movements recorded yet.'),
                ),
              )
            else
              ..._movements.take(20).map(_movementCard),

            const SizedBox(height: 12),

            const Text(
              'Live from the ERP (Bin and Stock Ledger). Pull down to refresh.',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.mutedGray,
              ),
            ),
          ],
        ),
        ),
      ),

      // Bottom navigation matching the Admin screens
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
              context.go('/admin/replenishments');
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

  Widget _summaryCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      height: 105,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0E5ED)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedGray,
                  ),
                ),
              ),
            ],
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w700,
              color: AppTheme.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _productCard(Map<String, dynamic> product) {
    final stock = (product['stock'] as num).toDouble();
    final threshold = (product['threshold'] as num).toDouble();
    final lowStock = stock <= threshold;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: lowStock
              ? Colors.orange.shade200
              : const Color(0xFFE0E5ED),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppTheme.primaryBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product['name'].toString(),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      product['code'].toString(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.mutedGray,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Add incoming stock',
                onPressed: () => _showAddStockSheet(product: product),
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: AppTheme.primaryBlue,
                ),
              ),
            ],
          ),

          const Divider(height: 24),

          Row(
            children: [
              Expanded(
                child: _metric(
                  'Available stock',
                  '${_formatNumber(stock)} ${product['unit']}',
                ),
              ),
              Expanded(
                child: _metric(
                  'Low-stock threshold',
                  '${_formatNumber(threshold)} ${product['unit']}',
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              Icon(
                lowStock
                    ? Icons.warning_amber_outlined
                    : Icons.check_circle_outline,
                color: lowStock ? Colors.orange : Colors.green,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  lowStock ? 'Low stock' : 'Stock available',
                  style: TextStyle(
                    color: lowStock ? Colors.orange.shade800 : Colors.green,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _showStockDetails(product),
                child: const Text('Details'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value) {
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

  Widget _movementCard(Map<String, dynamic> movement) {
    final incoming = movement['type'] == 'Incoming';
    final quantity = movement['quantity'] as num;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
              color: (incoming ? Colors.green : Colors.orange)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              incoming ? Icons.south_west : Icons.north_east,
              color: incoming ? Colors.green : Colors.orange,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movement['product'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  '${movement['type']} • ${movement['reference']}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.mutedGray,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _formatDate(movement['date'] as DateTime),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.mutedGray,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${incoming ? '+' : '-'}${_formatNumber(quantity)} ${movement['unit']}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: incoming ? Colors.green : Colors.orange.shade800,
            ),
          ),
        ],
      ),
    );
  }

  void _showStockDetails(Map<String, dynamic> product) {
    final productMovements = _movements
        .where((movement) => movement['product'] == product['name'])
        .toList();

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product['name'].toString(),
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                _detailRow('Product code', product['code'].toString()),
                _detailRow('Unit', product['unit'].toString()),
                _detailRow(
                  'Available stock',
                  '${_formatNumber(product['stock'] as num)} ${product['unit']}',
                ),
                _detailRow(
                  'Low-stock threshold',
                  '${_formatNumber(product['threshold'] as num)} ${product['unit']}',
                ),
                const Divider(height: 28),
                const Text(
                  'Movement records',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (productMovements.isEmpty)
                  const Text('No movement records for this product.')
                else
                  ...productMovements.map(
                    (movement) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(movement['type'].toString()),
                      subtitle: Text(
                        '${movement['reference']} • ${_formatDate(movement['date'] as DateTime)}',
                      ),
                      trailing: Text(
                        '${_formatNumber(movement['quantity'] as num)} ${movement['unit']}',
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _showAddStockSheet(product: product);
                    },
                    child: const Text('Add Incoming Stock'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppTheme.mutedGray),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  /// Creates a Stock Entry (receipt, issue or transfer) and submits it so
  /// the stock moves.
  Future<void> _showAddStockSheet({Map<String, dynamic>? product}) async {
    final saved = await showTransactionForm(
      context,
      spec: TransactionSpec.stockEntry,
      initialStockEntryType: 'Material Receipt',
      remarks: product == null ? null : 'Stock for ${product['name']}',
    );
    if (saved == null || !mounted) return;
    final name = saved['name'].toString();
    final done = await runWithProgress(
      context,
      () => RrApi.docs.submitDocument(Doctypes.stockEntry, name),
      success: 'Stock entry $name recorded.',
    );
    if (done == null && mounted) {
      showMessage(context, '$name was saved as Draft. Submit it from Logistics > Stock Movement.');
    }
    _load();
  }
}
