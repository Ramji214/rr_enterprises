import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../services/api/rr_api.dart';

class WarehouseInventoryScreen extends StatefulWidget {
  const WarehouseInventoryScreen({super.key});

  @override
  State<WarehouseInventoryScreen> createState() =>
      _WarehouseInventoryScreenState();
}

class _WarehouseInventoryScreenState
    extends State<WarehouseInventoryScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _selectedFilter = 'All';

  static const int _lowStockLimit = 10;

  /// Items with stock on hand (Bin) and allocated = quantity still to
  /// deliver on submitted Sales Orders.
  List<_InventoryProduct> _products = [];
  List<String> _warehouses = [];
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
        RrApi.all(Doctypes.item, filters: {'disabled': 0}, sortBy: 'item_name', sortOrder: 'asc'),
        RrApi.stockByItem(),
        RrApi.all(Doctypes.salesOrder, filters: [
          ['docstatus', '=', 1],
          ['per_delivered', '<', 100],
        ]),
        RrApi.names(Doctypes.warehouse),
      ]);
      final items = results[0] as List<Map<String, dynamic>>;
      final stock = results[1] as Map<String, num>;
      final orders = await RrApi.documents(
          Doctypes.salesOrder, results[2] as List<Map<String, dynamic>>);
      final allocated = <String, num>{};
      for (final o in orders) {
        for (final r in (o['items'] as List? ?? const []).whereType<Map>()) {
          final code = str(r['item_code']);
          final open = toNum(r['qty']) - toNum(r['delivered_qty']);
          if (open > 0) allocated[code] = (allocated[code] ?? 0) + open;
        }
      }
      if (!mounted) return;
      setState(() {
        _warehouses = results[3] as List<String>;
        _products = items.map((i) {
          final code = i['name'].toString();
          return _InventoryProduct(
            id: code,
            name: str(i['item_name'], code),
            category: str(i['item_group'], '-'),
            unit: str(i['stock_uom']),
            stock: (stock[code] ?? 0).round(),
            allocated: (allocated[code] ?? 0).round(),
            lowStockLimit: _lowStockLimit,
          );
        }).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _totalStock =>
      _products.fold(0, (sum, product) => sum + product.stock);

  int get _totalAllocated =>
      _products.fold(0, (sum, product) => sum + product.allocated);

  int get _lowStockCount => _products
      .where((product) => product.stock <= product.lowStockLimit)
      .length;

  List<_InventoryProduct> get _filteredProducts {
    final query = _searchController.text.trim().toLowerCase();

    return _products.where((product) {
      final matchesSearch = query.isEmpty ||
          product.name.toLowerCase().contains(query) ||
          product.id.toLowerCase().contains(query) ||
          product.category.toLowerCase().contains(query);

      final isLow = product.stock <= product.lowStockLimit;

      final matchesFilter = switch (_selectedFilter) {
        'Low Stock' => isLow,
        'Available' => !isLow,
        _ => true,
      };

      return matchesSearch && matchesFilter;
    }).toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Bottom navigation actions.
  void _onNavigationSelected(int index) {
    switch (index) {
      case 0:
        context.go('/logistics');
        break;

      case 1:
        // Inventory is already open.
        break;

      case 2:
        context.go('/logistics/stock-movement');
        break;

      case 3:
        context.go('/logistics/exceptions');
        break;
    }
  }

  Future<void> _showStockDialog(_InventoryProduct product) async {
    final quantityController = TextEditingController();
    final noteController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    String movementType = 'Stock In';
    String? warehouse = _warehouses.isEmpty ? null : _warehouses.first;

    try {
      final result = await showDialog<_StockMovementResult>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Text('Update ${product.name}'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current physical stock: ${product.stock}',
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: movementType,
                      decoration: const InputDecoration(
                        labelText: 'Movement type',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Stock In',
                          child: Text('Stock In'),
                        ),
                        DropdownMenuItem(
                          value: 'Stock Out',
                          child: Text('Stock Out'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            movementType = value;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: warehouse,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Warehouse',
                        border: OutlineInputBorder(),
                      ),
                      items: _warehouses
                          .map((w) => DropdownMenuItem(value: w, child: Text(w)))
                          .toList(),
                      validator: (v) => v == null ? 'Select a warehouse' : null,
                      onChanged: (v) => setDialogState(() => warehouse = v),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: quantityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Quantity',
                        hintText: 'Enter quantity',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final quantity = int.tryParse(value ?? '');

                        if (quantity == null || quantity <= 0) {
                          return 'Enter a quantity greater than zero';
                        }

                        if (movementType == 'Stock Out' &&
                            quantity > product.stock) {
                          return 'Quantity exceeds physical stock';
                        }

                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: noteController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Reason / reference (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                ),
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;

                  Navigator.pop(
                    dialogContext,
                    _StockMovementResult(
                      type: movementType,
                      quantity: int.parse(quantityController.text),
                      note: noteController.text.trim(),
                    ),
                  );
                },
                child: const Text('Save Movement'),
              ),
            ],
          ),
        ),
      );

      if (result == null || !mounted) return;

      final stockIn = result.type == 'Stock In';
      final saved = await runWithProgress(context, () async {
        final entry = await RrApi.docs.createDocument(Doctypes.stockEntry, {
          'stock_entry_type': stockIn ? 'Material Receipt' : 'Material Issue',
          'company': await RrApi.defaultCompany(),
          'posting_date': today(),
          if (stockIn) 'to_warehouse': warehouse else 'from_warehouse': warehouse,
          'remarks': result.note,
          'items': [
            {'item_code': product.id, 'qty': result.quantity},
          ],
        });
        await RrApi.docs.submitDocument(Doctypes.stockEntry, entry['name'].toString());
        return entry;
      });
      if (saved == null || !mounted) return;
      _load();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${result.type} recorded for ${product.name} (${saved['name']}). '
            'Quantity: ${result.quantity}.'
            '${result.note.isNotEmpty ? ' Note: ${result.note}' : ''}',
          ),
        ),
      );
    } finally {
      quantityController.dispose();
      noteController.dispose();
    }
  }

  void _showMovementHistory(_InventoryProduct product) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(22),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkBlue,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                product.id,
                style: const TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 20),
              _historyRow(
                Icons.inventory_2_outlined,
                'Physical stock',
                '${product.stock} units',
              ),
              _historyRow(
                Icons.lock_outline,
                'Allocated stock',
                '${product.allocated} units',
              ),
              _historyRow(
                Icons.check_circle_outline,
                'Available after allocation',
                '${(product.stock - product.allocated).clamp(0, product.stock)} units',
              ),
              const SizedBox(height: 12),
                const Text(
                  'Recent movements',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: RrApi.all(Doctypes.stockLedgerEntry,
                      filters: {'item_code': product.id},
                      sortBy: 'posting_date',
                      sortOrder: 'desc',
                      limit: 15),
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snap.hasError) {
                      return Text('Could not load history: ${snap.error}',
                          style: const TextStyle(color: Colors.red, fontSize: 12));
                    }
                    final rows = snap.data ?? const [];
                    if (rows.isEmpty) {
                      return const Text('No movements yet.',
                          style: TextStyle(color: AppTheme.mutedGray, fontSize: 12));
                    }
                    return Column(
                      children: [
                        for (final r in rows)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              toNum(r['actual_qty']) >= 0
                                  ? Icons.south_west
                                  : Icons.north_east,
                              color: toNum(r['actual_qty']) >= 0
                                  ? Colors.green
                                  : Colors.orange,
                            ),
                            title: Text('${str(r['voucher_no'])} • ${str(r['warehouse'])}'),
                            subtitle: Text(fmtDate(r['posting_date'])),
                            trailing: Text(
                              '${toNum(r['actual_qty']) >= 0 ? '+' : ''}${fmtQty(r['actual_qty'])}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _historyRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primaryBlue, size: 21),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final products = _filteredProducts;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.darkBlue,
        elevation: 0,
        toolbarHeight: 76,
        title: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Warehouse Inventory',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'RR Enterprises • Stock Management',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.mutedGray,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 5),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildBanner(),
            _buildSummary(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search products or categories',
                  prefixIcon: const Icon(Icons.search),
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
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            _buildFilters(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Product Inventory',
                      style: TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '${products.length} products',
                    style: const TextStyle(
                      color: AppTheme.mutedGray,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading || _error != null
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: ApiStateView(
                        loading: _loading,
                        error: _error,
                        onRetry: _load,
                        child: const SizedBox.shrink(),
                      ),
                    )
                  : products.isEmpty
                  ? _buildEmptyState()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
                      itemCount: products.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) =>
                          _buildProductCard(products[index]),
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFD6E8FA),
        selectedIndex: 1,
        onDestinationSelected: _onNavigationSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.warehouse_outlined),
            selectedIcon: Icon(Icons.warehouse_rounded),
            label: 'Inventory',
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_horiz_rounded),
            selectedIcon: Icon(Icons.swap_horiz),
            label: 'Stock Movement',
          ),
          NavigationDestination(
            icon: Icon(Icons.warning_amber_outlined),
            selectedIcon: Icon(Icons.warning_rounded),
            label: 'Exceptions',
          ),
        ],
      ),
    );
  }

  Widget _buildBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            AppTheme.primaryBlue,
            AppTheme.darkBlue,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(19),
      ),
      child: const Row(
        children: [
          CircleAvatar(
            radius: 27,
            backgroundColor: Color(0x33FFFFFF),
            child: Icon(
              Icons.warehouse_outlined,
              color: Colors.white,
              size: 29,
            ),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stock Control Centre',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Monitor products, stock levels and movements.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    final metrics = [
      _InventoryMetric(
        title: 'Physical Stock',
        value: '$_totalStock',
        icon: Icons.inventory_2_outlined,
        color: AppTheme.primaryBlue,
      ),
      _InventoryMetric(
        title: 'Allocated',
        value: '$_totalAllocated',
        icon: Icons.lock_outline,
        color: Colors.teal,
      ),
      _InventoryMetric(
        title: 'Low Stock',
        value: '$_lowStockCount',
        icon: Icons.warning_amber_rounded,
        color: Colors.orange,
      ),
    ];

    return SizedBox(
      height: 104,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        scrollDirection: Axis.horizontal,
        itemCount: metrics.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final metric = metrics[index];

          return Container(
            width: 142,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: Colors.black.withValues(alpha: 0.05),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(metric.icon, color: metric.color, size: 19),
                    const Spacer(),
                    Text(
                      metric.value,
                      style: TextStyle(
                        color: metric.color,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  metric.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilters() {
    const filters = ['All', 'Available', 'Low Stock'];

    return SizedBox(
      height: 46,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 2,
        ),
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final selected = _selectedFilter == filter;

          return ChoiceChip(
            label: Text(filter),
            selected: selected,
            showCheckmark: false,
            selectedColor: AppTheme.primaryBlue,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: selected ? Colors.white : AppTheme.darkBlue,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
            onSelected: (_) {
              setState(() => _selectedFilter = filter);
            },
          );
        },
      ),
    );
  }

  Widget _buildProductCard(_InventoryProduct product) {
    final isLow = product.stock <= product.lowStockLimit;
    final available =
        (product.stock - product.allocated).clamp(0, product.stock);

    final progress = product.lowStockLimit <= 0
        ? 0.0
        : (product.stock / (product.lowStockLimit * 3))
            .clamp(0.0, 1.0)
            .toDouble();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isLow
              ? Colors.orange.withValues(alpha: 0.35)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 48,
                width: 48,
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppTheme.primaryBlue,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${product.id} • ${product.category}',
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isLow
                      ? Colors.orange.withValues(alpha: 0.10)
                      : Colors.green.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isLow ? 'Low Stock' : 'Available',
                  style: TextStyle(
                    color: isLow
                        ? Colors.orange.shade900
                        : Colors.green.shade800,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              _quantityColumn('Physical', product.stock),
              _quantityColumn('Allocated', product.allocated),
              _quantityColumn('Available', available),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: Colors.black.withValues(alpha: 0.06),
              valueColor: AlwaysStoppedAnimation<Color>(
                isLow ? Colors.orange.shade700 : AppTheme.primaryBlue,
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Low-stock threshold: ${product.lowStockLimit} units',
            style: const TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 13),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showMovementHistory(product),
                icon: const Icon(Icons.history_rounded, size: 17),
                label: const Text('Stock Details'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.darkBlue,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _showStockDialog(product),
                icon: const Icon(Icons.add_box_outlined, size: 17),
                label: const Text('Update Stock'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quantityColumn(String label, int value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 60,
              color: AppTheme.primaryBlue,
            ),
            SizedBox(height: 14),
            Text(
              'No products found',
              style: TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 7),
            Text(
              'Try a different search or stock filter.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.mutedGray,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InventoryProduct {
  final String id;
  final String name;
  final String category;
  final String unit;
  final int allocated;
  final int lowStockLimit;

  int stock;

  _InventoryProduct({
    required this.id,
    required this.name,
    required this.category,
    this.unit = '',
    required this.stock,
    required this.allocated,
    required this.lowStockLimit,
  });
}

class _InventoryMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _InventoryMetric({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });
}

class _StockMovementResult {
  final String type;
  final int quantity;
  final String note;

  const _StockMovementResult({
    required this.type,
    required this.quantity,
    required this.note,
  });
}