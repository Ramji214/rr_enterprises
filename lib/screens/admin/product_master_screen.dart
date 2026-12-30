import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';

class ProductMasterScreen
    extends
        StatefulWidget {
  const ProductMasterScreen({super.key});

  @override
  State<
    ProductMasterScreen
  >
  createState() => _ProductMasterScreenState();
}

class _ProductMasterScreenState
    extends
        State<
          ProductMasterScreen
        >
    with
        SingleTickerProviderStateMixin {
  late final TabController _tabController;

  final TextEditingController _searchController = TextEditingController();

  String _productFilter = 'All';
  String _stockFilter = 'All';
  String _stockSearch = '';

  /// Items at or below this quantity count as low stock (Item has no
  /// reorder level in the mobile API yet).
  static const double _lowStockThreshold = 10;

  List<String> _units = [];
  List<String> _itemGroups = [];
  List<String> _warehouses = [];

  /// Items mapped to the keys the cards use: code, name, unit, price,
  /// stock, threshold, active, group, buying.
  List<Map<String, dynamic>> _products = [];

  /// Recent Stock Ledger Entries: productCode, type, quantity, reference, date.
  List<Map<String, dynamic>> _movements = [];

  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
    );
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
        RrApi.names(Doctypes.item, filters: {'disabled': 1}),
        RrApi.stockByItem(),
        RrApi.all(Doctypes.stockLedgerEntry,
            sortBy: 'posting_date', sortOrder: 'desc', limit: 100),
        RrApi.names(Doctypes.uom),
        RrApi.names(Doctypes.itemGroup),
        RrApi.names(Doctypes.warehouse),
      ]);
      final items = results[0] as List<Map<String, dynamic>>;
      final disabled = (results[1] as List<String>).toSet();
      final stock = results[2] as Map<String, num>;
      final ledger = results[3] as List<Map<String, dynamic>>;
      if (!mounted) return;
      setState(() {
        _products = items.map((i) {
          final code = i['name'].toString();
          return <String, dynamic>{
            'code': code,
            'name': str(i['item_name'], code),
            'unit': str(i['stock_uom']),
            'group': str(i['item_group']),
            'price': toNum(i['standard_selling_rate']).toDouble(),
            'buying': toNum(i['standard_buying_rate']).toDouble(),
            'stock': (stock[code] ?? 0).toDouble(),
            'threshold': _lowStockThreshold,
            'active': !disabled.contains(code),
            'modified': i['modified'],
          };
        }).toList();
        _movements = ledger.map((m) {
          final qty = toNum(m['actual_qty']).toDouble();
          return <String, dynamic>{
            'productCode': str(m['item_code']),
            'type': qty >= 0 ? 'Incoming' : 'Outgoing',
            'quantity': qty.abs(),
            'reference': '${str(m['voucher_no'])} • ${str(m['warehouse'])}',
            'date': DateTime.tryParse(str(m['posting_date'])),
          };
        }).toList();
        _units = results[4] as List<String>;
        _itemGroups = results[5] as List<String>;
        _warehouses = results[6] as List<String>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleActive(Map<String, dynamic> product) async {
    final active = product['active'] == true;
    final done = await runWithProgress(
      context,
      () => RrApi.docs.updateDocument(Doctypes.item, product['code'].toString(), {
        'disabled': active ? 1 : 0,
      }),
      success: active ? 'Product deactivated.' : 'Product activated.',
    );
    if (done != null) _load();
  }

  Future<void> _deleteProduct(Map<String, dynamic> product) async {
    final ok = await confirmAction(
      context,
      title: 'Delete product',
      message: 'Delete ${product['name']} (${product['code']})? Items with stock history cannot be deleted; deactivate them instead.',
      confirm: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final done = await runWithProgress(context, () async {
      await RrApi.docs.deleteDocument(Doctypes.item, product['code'].toString());
      return true;
    }, success: 'Product deleted.');
    if (done != null) _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  int get _activeCount => _products
      .where(
        (
          p,
        ) =>
            p['active'] ==
            true,
      )
      .length;

  int get _lowStockCount => _products.where((
    p,
  ) {
    return (p['stock'] as num) <=
        (p['threshold'] as num);
  }).length;

  List<
    Map<
      String,
      dynamic
    >
  >
  get _visibleProducts {
    final query = _searchController.text.trim().toLowerCase();

    return _products.where((
      p,
    ) {
      final matchesSearch =
          p['name'].toString().toLowerCase().contains(
            query,
          ) ||
          p['code'].toString().toLowerCase().contains(
            query,
          );

      final lowStock =
          (p['stock'] as num) <=
          (p['threshold'] as num);

      final matchesFilter = switch (_productFilter) {
        'Active' =>
          p['active'] ==
              true,
        'Inactive' =>
          p['active'] ==
              false,
        'Low stock' => lowStock,
        _ => true,
      };

      return matchesSearch &&
          matchesFilter;
    }).toList();
  }

  List<
    Map<
      String,
      dynamic
    >
  >
  get _visibleStockProducts {
    return _products.where((
      p,
    ) {
      final query = _stockSearch.toLowerCase().trim();
      final matchesSearch =
          p['name'].toString().toLowerCase().contains(
            query,
          ) ||
          p['code'].toString().toLowerCase().contains(
            query,
          );

      final lowStock =
          (p['stock'] as num) <=
          (p['threshold'] as num);

      final matchesFilter = switch (_stockFilter) {
        'Low stock' => lowStock,
        'Healthy' => !lowStock,
        _ => true,
      };

      return matchesSearch &&
          matchesFilter;
    }).toList();
  }

  String _formatNumber(
    num value,
  ) {
    return value ==
            value
                .roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(
            2,
          );
  }

  String _formatDate(
    DateTime date,
  ) {
    final day = date.day.toString().padLeft(
      2,
      '0',
    );
    final month = date.month.toString().padLeft(
      2,
      '0',
    );
    return '$day/$month/${date.year}';
  }

  void _showMessage(
    String message,
  ) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(
      SnackBar(
        content: Text(
          message,
        ),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(
          12,
          0,
          12,
          85,
        ),
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        title: const Text(
          'Inventory',
        ),
        actions: [
          IconButton(
            tooltip: 'Add product',
            icon: const Icon(
              Icons.add_circle_outline,
            ),
            onPressed: () => _openProductForm(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.lightGold,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(
              icon: Icon(
                Icons.inventory_2_outlined,
              ),
              text: 'Products',
            ),
            Tab(
              icon: Icon(
                Icons.warehouse_outlined,
              ),
              text: 'Stock Management',
            ),
          ],
        ),
      ),
      body: _loading || _error != null
          ? ApiStateView(
              loading: _loading,
              error: _error,
              onRetry: _load,
              child: const SizedBox.shrink(),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                RefreshIndicator(onRefresh: _load, child: _buildProductsTab()),
                RefreshIndicator(onRefresh: _load, child: _buildStockTab()),
              ],
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 4,
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.primaryBlue.withValues(
          alpha: 0.15,
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected:
            (
              index,
            ) {
              switch (index) {
                case 0:
                  context.go(
                    '/admin',
                  );
                  break;
                case 1:
                  context.go(
                    '/admin/entrepreneurs',
                  );
                  break;
                case 2:
                  context.go(
                    '/admin/orders',
                  );
                  break;
                case 3:
                  context.go(
                    '/admin/replenishments',
                  );
                  break;
                case 4:
                  context.go(
                    '/admin/inventory',
                  );
                  break;
              }
            },
        destinations: const [
          NavigationDestination(
            icon: Icon(
              Icons.grid_view_outlined,
            ),
            selectedIcon: Icon(
              Icons.grid_view,
            ),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(
              Icons.groups_outlined,
            ),
            selectedIcon: Icon(
              Icons.groups,
            ),
            label: 'Women',
          ),
          NavigationDestination(
            icon: Icon(
              Icons.receipt_long_outlined,
            ),
            selectedIcon: Icon(
              Icons.receipt_long,
            ),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(
              Icons.sync_outlined,
            ),
            selectedIcon: Icon(
              Icons.sync,
            ),
            label: 'Requests',
          ),
          NavigationDestination(
            icon: Icon(
              Icons.apps_outlined,
            ),
            selectedIcon: Icon(
              Icons.apps,
            ),
            label: 'Modules',
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PRODUCTS TAB
  // ---------------------------------------------------------------------------

  Widget _buildProductsTab() {
    final products = _visibleProducts;

    return ListView(
      padding: const EdgeInsets.all(
        16,
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: _summaryCard(
                'Total products',
                '${_products.length}',
                Icons.inventory_2_outlined,
                AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(
              width: 12,
            ),
            Expanded(
              child: _summaryCard(
                'Active',
                '$_activeCount',
                Icons.check_circle_outline,
                Colors.green,
              ),
            ),
          ],
        ),
        const SizedBox(
          height: 12,
        ),
        Row(
          children: [
            Expanded(
              child: _summaryCard(
                'Low stock',
                '$_lowStockCount',
                Icons.warning_amber_outlined,
                Colors.orange,
              ),
            ),
            const SizedBox(
              width: 12,
            ),
            Expanded(
              child: _summaryCard(
                'Inactive',
                '${_products.length - _activeCount}',
                Icons.pause_circle_outline,
                Colors.grey,
              ),
            ),
          ],
        ),
        const SizedBox(
          height: 24,
        ),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Products',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.darkBlue,
                ),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _openProductForm(),
              icon: const Icon(
                Icons.add,
                size: 18,
              ),
              label: const Text(
                'Add Product',
              ),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(
                  0,
                  42,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: AppTheme.darkBlue,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(
          height: 12,
        ),
        TextField(
          controller: _searchController,
          onChanged:
              (
                _,
              ) => setState(
                () {},
              ),
          decoration: InputDecoration(
            hintText: 'Search product name or code',
            prefixIcon: const Icon(
              Icons.search,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                10,
              ),
            ),
          ),
        ),
        const SizedBox(
          height: 12,
        ),
        _filterChips(
          values: const [
            'All',
            'Active',
            'Inactive',
            'Low stock',
          ],
          selected: _productFilter,
          onSelected:
              (
                value,
              ) {
                setState(
                  () => _productFilter = value,
                );
              },
        ),
        const SizedBox(
          height: 16,
        ),
        Text(
          '${products.length} products found',
          style: const TextStyle(
            color: AppTheme.mutedGray,
          ),
        ),
        const SizedBox(
          height: 12,
        ),
        if (products.isEmpty)
          const Padding(
            padding: EdgeInsets.all(
              32,
            ),
            child: Center(
              child: Text(
                'No products found',
              ),
            ),
          )
        else
          ...products.map(
            _productCard,
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // STOCK MANAGEMENT TAB
  // ---------------------------------------------------------------------------

  Widget _buildStockTab() {
    final products = _visibleStockProducts;

    return ListView(
      padding: const EdgeInsets.all(
        16,
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: _summaryCard(
                'Stock items',
                '${_products.length}',
                Icons.warehouse_outlined,
                AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(
              width: 12,
            ),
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
        const SizedBox(
          height: 16,
        ),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _openStockForm(),
            icon: const Icon(
              Icons.add_box_outlined,
            ),
            label: const Text(
              'Record Incoming Stock',
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                0,
                48,
              ),
              backgroundColor: AppTheme.darkBlue,
              foregroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(
          height: 20,
        ),
        if (_lowStockCount >
            0)
          Container(
            padding: const EdgeInsets.all(
              14,
            ),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              border: Border.all(
                color: Colors.orange.shade200,
              ),
              borderRadius: BorderRadius.circular(
                12,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.orange.shade800,
                  size: 28,
                ),
                const SizedBox(
                  width: 10,
                ),
                Expanded(
                  child: Text(
                    '$_lowStockCount product(s) are at or below their low-stock threshold.',
                    style: TextStyle(
                      color: Colors.orange.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(
          height: 22,
        ),
        const Text(
          'Current Stock',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: AppTheme.darkBlue,
          ),
        ),
        const SizedBox(
          height: 12,
        ),
        TextField(
          onChanged:
              (
                value,
              ) => setState(
                () => _stockSearch = value,
              ),
          decoration: InputDecoration(
            hintText: 'Search stock by product or code',
            prefixIcon: const Icon(
              Icons.search,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                10,
              ),
            ),
          ),
        ),
        const SizedBox(
          height: 12,
        ),
        _filterChips(
          values: const [
            'All',
            'Low stock',
            'Healthy',
          ],
          selected: _stockFilter,
          onSelected:
              (
                value,
              ) {
                setState(
                  () => _stockFilter = value,
                );
              },
        ),
        const SizedBox(
          height: 12,
        ),
        if (products.isEmpty)
          const Padding(
            padding: EdgeInsets.all(
              24,
            ),
            child: Center(
              child: Text(
                'No matching stock items',
              ),
            ),
          )
        else
          ...products.map(
            _stockCard,
          ),
        const SizedBox(
          height: 24,
        ),
        const Text(
          'Stock Movement History',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: AppTheme.darkBlue,
          ),
        ),
        const SizedBox(
          height: 6,
        ),
        const Text(
          'Incoming stock and recorded stock changes.',
          style: TextStyle(
            color: AppTheme.mutedGray,
            fontSize: 12,
          ),
        ),
        const SizedBox(
          height: 12,
        ),
        if (_movements.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(
                20,
              ),
              child: Text(
                'No stock movements recorded.',
              ),
            ),
          )
        else
          ..._movements.reversed
              .take(
                30,
              )
              .map(
                _movementCard,
              ),
        const SizedBox(
          height: 12,
        ),
        const Text(
          'Demo only: stock records are held in memory and reset when the app restarts.',
          style: TextStyle(
            color: AppTheme.mutedGray,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SHARED UI COMPONENTS
  // ---------------------------------------------------------------------------

  Widget _summaryCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      height: 105,
      padding: const EdgeInsets.all(
        12,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          10,
        ),
        border: Border.all(
          color: const Color(
            0xFFE0E5ED,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                icon,
                color: color,
                size: 20,
              ),
              const SizedBox(
                width: 6,
              ),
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
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppTheme.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChips({
    required List<
      String
    >
    values,
    required String selected,
    required ValueChanged<
      String
    >
    onSelected,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: values.map((
          value,
        ) {
          final isSelected =
              selected ==
              value;

          return Padding(
            padding: const EdgeInsets.only(
              right: 8,
            ),
            child: ChoiceChip(
              label: Text(
                value,
              ),
              selected: isSelected,
              selectedColor: AppTheme.darkBlue,
              backgroundColor: Colors.white,
              showCheckmark: false,
              labelStyle: TextStyle(
                color: isSelected
                    ? Colors.white
                    : AppTheme.black,
              ),
              onSelected:
                  (
                    _,
                  ) => onSelected(
                    value,
                  ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _productCard(
    Map<
      String,
      dynamic
    >
    product,
  ) {
    final stock = (product['stock'] as num).toDouble();
    final threshold = (product['threshold'] as num).toDouble();
    final active =
        product['active'] ==
        true;
    final lowStock =
        stock <=
        threshold;

    return Container(
      margin: const EdgeInsets.only(
        bottom: 12,
      ),
      padding: const EdgeInsets.all(
        14,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          10,
        ),
        border: Border.all(
          color: const Color(
            0xFFE0E5ED,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(
                  10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue.withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(
                    8,
                  ),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppTheme.primaryBlue,
                ),
              ),
              const SizedBox(
                width: 12,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product['name'].toString(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(
                      height: 4,
                    ),
                    Text(
                      product['code'].toString(),
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _statusBadge(
                active
                    ? 'Active'
                    : 'Inactive',
              ),
              PopupMenuButton<
                String
              >(
                onSelected:
                    (
                      value,
                    ) {
                      if (value ==
                          'edit') {
                        _openProductForm(
                          product: product,
                        );
                      } else if (value ==
                          'toggle') {
                        _toggleActive(product);
                      } else if (value == 'delete') {
                        _deleteProduct(product);
                      }
                    },
                itemBuilder:
                    (
                      _,
                    ) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text(
                          'Edit product',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'toggle',
                        child: Text(
                          active
                              ? 'Deactivate product'
                              : 'Activate product',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete product'),
                      ),
                    ],
              ),
            ],
          ),
          const Divider(
            height: 24,
          ),
          Row(
            children: [
              Expanded(
                child: _metric(
                  'Unit price',
                  '₹${_formatNumber(product['price'] as num)}',
                ),
              ),
              Expanded(
                child: _metric(
                  'Available stock',
                  '${_formatNumber(stock)} ${product['unit']}',
                ),
              ),
            ],
          ),
          const SizedBox(
            height: 10,
          ),
          Row(
            children: [
              Icon(
                lowStock
                    ? Icons.warning_amber_outlined
                    : Icons.check_circle_outline,
                color: lowStock
                    ? Colors.orange
                    : Colors.green,
                size: 17,
              ),
              const SizedBox(
                width: 5,
              ),
              Expanded(
                child: Text(
                  lowStock
                      ? 'Low stock'
                      : 'Stock available',
                  style: TextStyle(
                    color: lowStock
                        ? Colors.orange
                        : Colors.green,
                    fontSize: 12,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  _tabController.animateTo(
                    1,
                  );
                  _showStockDetails(
                    product,
                  );
                },
                child: const Text(
                  'Stock details',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stockCard(
    Map<
      String,
      dynamic
    >
    product,
  ) {
    final stock = (product['stock'] as num).toDouble();
    final threshold = (product['threshold'] as num).toDouble();
    final lowStock =
        stock <=
        threshold;

    return Container(
      margin: const EdgeInsets.only(
        bottom: 12,
      ),
      padding: const EdgeInsets.all(
        14,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          10,
        ),
        border: Border.all(
          color: lowStock
              ? Colors.orange.shade200
              : const Color(
                  0xFFE0E5ED,
                ),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(
                  10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue.withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(
                    8,
                  ),
                ),
                child: const Icon(
                  Icons.warehouse_outlined,
                  color: AppTheme.primaryBlue,
                ),
              ),
              const SizedBox(
                width: 12,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product['name'].toString(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(
                      height: 4,
                    ),
                    Text(
                      product['code'].toString(),
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Add incoming stock',
                onPressed: () => _openStockForm(
                  product: product,
                ),
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: AppTheme.primaryBlue,
                ),
              ),
            ],
          ),
          const Divider(
            height: 24,
          ),
          Row(
            children: [
              Expanded(
                child: _metric(
                  'Available quantity',
                  '${_formatNumber(stock)} ${product['unit']}',
                ),
              ),
              Expanded(
                child: _metric(
                  'Threshold',
                  '${_formatNumber(threshold)} ${product['unit']}',
                ),
              ),
            ],
          ),
          const SizedBox(
            height: 12,
          ),
          Row(
            children: [
              Icon(
                lowStock
                    ? Icons.warning_amber_outlined
                    : Icons.check_circle_outline,
                size: 17,
                color: lowStock
                    ? Colors.orange
                    : Colors.green,
              ),
              const SizedBox(
                width: 6,
              ),
              Expanded(
                child: Text(
                  lowStock
                      ? 'Low stock'
                      : 'Stock available',
                  style: TextStyle(
                    color: lowStock
                        ? Colors.orange
                        : Colors.green,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _showStockDetails(
                  product,
                ),
                child: const Text(
                  'Details',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(
    String label,
    String value,
  ) {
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
        const SizedBox(
          height: 5,
        ),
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

  Widget _statusBadge(
    String status,
  ) {
    final color =
        status ==
            'Active'
        ? Colors.green
        : Colors.grey;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(
          alpha: 0.12,
        ),
        borderRadius: BorderRadius.circular(
          6,
        ),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _movementCard(
    Map<
      String,
      dynamic
    >
    movement,
  ) {
    final code = movement['productCode'].toString();

    final product = _products
        .cast<
          Map<
            String,
            dynamic
          >?
        >()
        .firstWhere(
          (
            p,
          ) =>
              p?['code'] ==
              code,
          orElse: () => null,
        );

    final name =
        product?['name']?.toString() ??
        code;
    final unit =
        product?['unit']?.toString() ??
        '';
    final type = movement['type'].toString();
    final incoming = type == 'Incoming';
    final date = movement['date'] as DateTime?;

    return Container(
      margin: const EdgeInsets.only(
        bottom: 10,
      ),
      padding: const EdgeInsets.all(
        14,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          10,
        ),
        border: Border.all(
          color: const Color(
            0xFFE0E5ED,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(
              10,
            ),
            decoration: BoxDecoration(
              color:
                  (incoming
                          ? Colors.green
                          : Colors.orange)
                      .withValues(
                        alpha: 0.12,
                      ),
              borderRadius: BorderRadius.circular(
                10,
              ),
            ),
            child: Icon(
              incoming
                  ? Icons.south_west
                  : Icons.north_east,
              color: incoming
                  ? Colors.green
                  : Colors.orange,
            ),
          ),
          const SizedBox(
            width: 12,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(
                  height: 4,
                ),
                Text(
                  '$type • ${movement['reference']}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.mutedGray,
                  ),
                ),
                const SizedBox(
                  height: 3,
                ),
                Text(
                  date ==
                          null
                      ? '-'
                      : _formatDate(
                          date,
                        ),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.mutedGray,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(
            width: 8,
          ),
          Text(
            '${incoming ? '+' : '-'}${_formatNumber(movement['quantity'] as num)} $unit',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: incoming
                  ? Colors.green
                  : Colors.orange,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PRODUCT DETAILS AND PRODUCT FORM
  // ---------------------------------------------------------------------------

  void _showStockDetails(
    Map<
      String,
      dynamic
    >
    product,
  ) {
    final movements = _movements
        .where(
          (
            m,
          ) =>
              m['productCode'] ==
              product['code'],
        )
        .toList()
        .reversed
        .toList();

    showModalBottomSheet<
      void
    >(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder:
          (
            sheetContext,
          ) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(
                20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product['name'].toString(),
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(
                    height: 16,
                  ),
                  _detail(
                    'Product code',
                    product['code'].toString(),
                  ),
                  _detail(
                    'Unit',
                    product['unit'].toString(),
                  ),
                  _detail(
                    'Available stock',
                    '${_formatNumber(product['stock'] as num)} ${product['unit']}',
                  ),
                  _detail(
                    'Low-stock threshold',
                    '${_formatNumber(product['threshold'] as num)} ${product['unit']}',
                  ),
                  const Divider(
                    height: 28,
                  ),
                  const Text(
                    'Movement records',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(
                    height: 8,
                  ),
                  if (movements.isEmpty)
                    const Text(
                      'No movements recorded.',
                    )
                  else
                    ...movements.map(
                      (
                        movement,
                      ) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          movement['type'].toString(),
                        ),
                        subtitle: Text(
                          movement['reference'].toString(),
                        ),
                        trailing: Text(
                          _formatNumber(
                            movement['quantity'] as num,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(
                    height: 12,
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(
                          sheetContext,
                        );
                        _openProductForm(
                          product: product,
                        );
                      },
                      child: const Text(
                        'Edit product',
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
    );
  }

  Widget _detail(
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 6,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppTheme.mutedGray,
              ),
            ),
          ),
          const SizedBox(
            width: 12,
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openProductForm({
    Map<String, dynamic>? product,
  }) {
    final formKey = GlobalKey<FormState>();
    final codeController = TextEditingController(text: product?['code']?.toString() ?? '');
    final nameController = TextEditingController(text: product?['name']?.toString() ?? '');
    final priceController = TextEditingController(
        text: product == null ? '' : _formatNumber(product['price'] as num));
    final buyingController = TextEditingController(
        text: product == null ? '' : _formatNumber(product['buying'] as num));
    final stockController = TextEditingController(text: '0');

    String? unit = _units.contains(product?['unit'])
        ? product!['unit'].toString()
        : (_units.isEmpty ? null : _units.first);
    String? group = _itemGroups.contains(product?['group'])
        ? product!['group'].toString()
        : (_itemGroups.isEmpty ? null : _itemGroups.first);
    String? warehouse = _warehouses.isEmpty ? null : _warehouses.first;
    bool active = product?['active'] as bool? ?? true;
    bool saving = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.cream,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> save() async {
              if (!formKey.currentState!.validate()) return;
              setSheetState(() => saving = true);
              final data = <String, dynamic>{
                'item_name': nameController.text.trim(),
                'item_group': group,
                'stock_uom': unit,
                'standard_selling_rate': toNum(priceController.text),
                'standard_buying_rate': toNum(buyingController.text),
                'disabled': active ? 0 : 1,
              };
              try {
                if (product == null) {
                  final code = codeController.text.trim().toUpperCase();
                  await RrApi.docs.createDocument(Doctypes.item, {
                    'item_code': code,
                    ...data,
                  });
                  // Opening stock is booked as a submitted Material Receipt.
                  final opening = toNum(stockController.text);
                  if (opening > 0 && warehouse != null) {
                    final entry = await RrApi.docs.createDocument(Doctypes.stockEntry, {
                      'stock_entry_type': 'Material Receipt',
                      'company': await RrApi.defaultCompany(),
                      'posting_date': today(),
                      'to_warehouse': warehouse,
                      'remarks': 'Opening stock for $code',
                      'items': [
                        {'item_code': code, 'qty': opening},
                      ],
                    });
                    await RrApi.docs.submitDocument(
                        Doctypes.stockEntry, entry['name'].toString());
                  }
                } else {
                  await RrApi.docs.updateDocument(
                    Doctypes.item,
                    product['code'].toString(),
                    {...data, 'modified': product['modified']},
                  );
                }
                if (sheetContext.mounted) Navigator.pop(sheetContext);
                _showMessage(product == null ? 'Product added.' : 'Product updated.');
                _load();
              } catch (e) {
                if (sheetContext.mounted) setSheetState(() => saving = false);
                if (mounted) showApiError(this.context, e);
              }
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        product == null ? 'Add Product' : 'Edit Product',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.darkBlue,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (product == null)
                        _formField(codeController, 'Product code (Item code)',
                            requiredField: true)
                      else
                        InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Product code',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(),
                          ),
                          child: Text(product['code'].toString()),
                        ),
                      const SizedBox(height: 12),
                      _formField(nameController, 'Product name', requiredField: true),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: group,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Item group',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                        items: _itemGroups
                            .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                            .toList(),
                        validator: (v) => v == null ? 'Select an item group' : null,
                        onChanged: (v) => setSheetState(() => group = v),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: unit,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Unit of measurement',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                        items: _units
                            .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                            .toList(),
                        validator: (v) => v == null ? 'Select a unit' : null,
                        onChanged: (v) => setSheetState(() => unit = v),
                      ),
                      const SizedBox(height: 12),
                      _formField(priceController, 'Selling price (₹)', numeric: true),
                      const SizedBox(height: 12),
                      _formField(buyingController, 'Buying price (₹)', numeric: true),
                      if (product == null) ...[
                        const SizedBox(height: 12),
                        _formField(stockController, 'Opening stock', numeric: true),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: warehouse,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Opening stock warehouse',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(),
                          ),
                          items: _warehouses
                              .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                              .toList(),
                          onChanged: (v) => setSheetState(() => warehouse = v),
                        ),
                      ],
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Product is active'),
                        value: active,
                        onChanged: (v) => setSheetState(() => active = v),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: saving ? null : save,
                          child: Text(saving
                              ? 'Saving...'
                              : product == null
                                  ? 'Save Product'
                                  : 'Save Changes'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _formField(
    TextEditingController controller,
    String label, {
    bool numeric = false,
    bool requiredField = false,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(
              decimal: true,
            )
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: const OutlineInputBorder(),
      ),
      validator:
          (
            value,
          ) {
            if (requiredField &&
                (value ==
                        null ||
                    value.trim().isEmpty)) {
              return 'Required';
            }

            if (numeric) {
              final number = double.tryParse(
                value ??
                    '',
              );
              if (number ==
                      null ||
                  !number.isFinite ||
                  number <
                      0) {
                return 'Enter a valid number (0 or higher)';
              }
            }

            return null;
          },
    );
  }

  // ---------------------------------------------------------------------------
  // INCOMING STOCK FORM
  // ---------------------------------------------------------------------------

  /// Records received stock as a submitted Material Receipt Stock Entry.
  void _openStockForm({
    Map<String, dynamic>? product,
  }) {
    if (_products.isEmpty || !mounted) return;

    final parentContext = context;
    final formKey = GlobalKey<FormState>();
    final quantityController = TextEditingController();
    final referenceController = TextEditingController();

    String selectedCode = (product ?? _products.first)['code'].toString();
    String? warehouse = _warehouses.isEmpty ? null : _warehouses.first;
    DateTime selectedDate = DateTime.now();
    bool isSaving = false;

    showModalBottomSheet<void>(
      context: parentContext,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.cream,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final selectedProduct =
                _products.firstWhere((p) => p['code'] == selectedCode);

            Future<void> save() async {
              if (!formKey.currentState!.validate()) return;
              setSheetState(() => isSaving = true);
              try {
                final entry = await RrApi.docs.createDocument(Doctypes.stockEntry, {
                  'stock_entry_type': 'Material Receipt',
                  'company': await RrApi.defaultCompany(),
                  'posting_date': apiDate(selectedDate),
                  'to_warehouse': warehouse,
                  'invoice_no': referenceController.text.trim(),
                  'remarks': 'Incoming stock ${referenceController.text.trim()}',
                  'items': [
                    {
                      'item_code': selectedCode,
                      'qty': double.parse(quantityController.text.trim()),
                    },
                  ],
                });
                await RrApi.docs.submitDocument(Doctypes.stockEntry, entry['name'].toString());
                if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                _showMessage('Incoming stock recorded (${entry['name']}).');
                _load();
              } catch (e) {
                if (sheetContext.mounted) setSheetState(() => isSaving = false);
                if (mounted) showApiError(parentContext, e);
              }
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 20, 20, MediaQuery.of(sheetContext).viewInsets.bottom + 20),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Record Incoming Stock',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.darkBlue,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Creates and submits a Material Receipt in the ERP.',
                        style: TextStyle(color: AppTheme.mutedGray),
                      ),
                      const SizedBox(height: 20),
                      DropdownButtonFormField<String>(
                        initialValue: selectedCode,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Product',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                        items: _products
                            .map((p) => DropdownMenuItem<String>(
                                  value: p['code'].toString(),
                                  child: Text('${p['name']} (${p['unit']})',
                                      overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: isSaving
                            ? null
                            : (v) {
                                if (v != null) setSheetState(() => selectedCode = v);
                              },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: warehouse,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Received into warehouse',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                        items: _warehouses
                            .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                            .toList(),
                        validator: (v) => v == null ? 'Select a warehouse' : null,
                        onChanged: isSaving ? null : (v) => setSheetState(() => warehouse = v),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: quantityController,
                        enabled: !isSaving,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Quantity (${selectedProduct['unit']})',
                          filled: true,
                          fillColor: Colors.white,
                          border: const OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final q = double.tryParse(value?.trim() ?? '');
                          if (q == null || !q.isFinite || q <= 0) {
                            return 'Enter a quantity greater than zero';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: referenceController,
                        enabled: !isSaving,
                        decoration: const InputDecoration(
                          labelText: 'Reference / invoice number',
                          hintText: 'e.g. DMM-815',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Enter a reference number'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.calendar_month),
                        title: const Text('Received date'),
                        subtitle: Text(_formatDate(selectedDate)),
                        trailing: const Icon(Icons.edit_calendar),
                        onTap: isSaving
                            ? null
                            : () async {
                                final picked = await showDatePicker(
                                  context: sheetContext,
                                  initialDate: selectedDate,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime.now(),
                                );
                                if (picked != null && sheetContext.mounted) {
                                  setSheetState(() => selectedDate = picked);
                                }
                              },
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: isSaving ? null : save,
                          icon: const Icon(Icons.save_outlined),
                          label: Text(isSaving ? 'Recording...' : 'Record Stock'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
