
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../services/api/rr_api.dart';
import '../../widgets/transaction_form.dart';

enum MovementType { stockIn, stockOut }

class StockMovementScreen extends StatefulWidget {
  const StockMovementScreen({super.key});

  @override
  State<StockMovementScreen> createState() =>
      _StockMovementScreenState();
}

class _StockMovementScreenState extends State<StockMovementScreen> {
  final TextEditingController _searchController =
      TextEditingController();

  String _filter = 'All';

  /// Stock Entries (Material Receipt = in; Issue and Transfer = out of the
  /// source warehouse), newest first.
  List<_Movement> _movements = [];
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
      final rows = await RrApi.all(Doctypes.stockEntry,
          sortBy: 'posting_date', sortOrder: 'desc', limit: 100);
      final docs = await RrApi.documents(Doctypes.stockEntry, rows);
      if (!mounted) return;
      setState(() {
        _movements = docs.map((d) {
          final type = str(d['stock_entry_type']);
          final items = (d['items'] as List? ?? const []).whereType<Map>().toList();
          final status = switch (toInt(d['docstatus'])) {
            0 => 'Draft',
            1 => 'Submitted',
            _ => 'Cancelled',
          };
          final route = type == 'Material Transfer'
              ? '${str(d['from_warehouse'])} → ${str(d['to_warehouse'])}'
              : str(d['to_warehouse'], str(d['from_warehouse']));
          return _Movement(
            id: str(d['name']),
            product: items.isEmpty
                ? '-'
                : items.map((i) => str(i['item_name'], str(i['item_code']))).join(', '),
            productId: items.map((i) => str(i['item_code'])).join(', '),
            type: type == 'Material Receipt' ? MovementType.stockIn : MovementType.stockOut,
            quantity: toNum(d['total_qty']).round(),
            reference: '$type • $route • $status',
            note: str(d['remarks'], str(d['invoice_no'], '-')),
            date: DateTime.tryParse(str(d['posting_date'])) ?? DateTime.now(),
          );
        }).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newMovement() async {
    final saved = await showTransactionForm(context, spec: TransactionSpec.stockEntry);
    if (saved == null || !mounted) return;
    final name = saved['name'].toString();
    final submit = await confirmAction(
      context,
      title: 'Submit $name?',
      message: 'Stock moves only after the entry is submitted.',
      confirm: 'Submit',
    );
    if (submit && mounted) {
      await runWithProgress(
        context,
        () => RrApi.docs.submitDocument(Doctypes.stockEntry, name),
        success: '$name submitted.',
      );
    }
    _load();
  }

  List<_Movement> get _filteredMovements {
    final query = _searchController.text.trim().toLowerCase();

    return _movements.where((movement) {
      final matchesSearch = query.isEmpty ||
          movement.id.toLowerCase().contains(query) ||
          movement.product.toLowerCase().contains(query) ||
          movement.productId.toLowerCase().contains(query) ||
          movement.reference.toLowerCase().contains(query);

      final matchesFilter = _filter == 'All' ||
          (_filter == 'Stock In' &&
              movement.type == MovementType.stockIn) ||
          (_filter == 'Stock Out' &&
              movement.type == MovementType.stockOut);

      return matchesSearch && matchesFilter;
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  int get _totalIn => _movements
      .where((m) => m.type == MovementType.stockIn)
      .fold(0, (sum, m) => sum + m.quantity);

  int get _totalOut => _movements
      .where((m) => m.type == MovementType.stockOut)
      .fold(0, (sum, m) => sum + m.quantity);

  int get _todayCount {
    final now = DateTime.now();
    return _movements.where((m) =>
        m.date.year == now.year &&
        m.date.month == now.month &&
        m.date.day == now.day).length;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return '$day/$month/${date.year} • $hour:$minute $period';
  }

  Future<void> _showDetails(_Movement movement) async {
    final changed = await showDocumentSheet(
      context,
      doctype: Doctypes.stockEntry,
      name: movement.id,
      editSpec: TransactionSpec.stockEntry,
      headerFields: const [
        'stock_entry_type',
        'posting_date',
        'from_warehouse',
        'to_warehouse',
        'supplier',
        'customer',
        'invoice_no',
        'total_qty',
        'remarks',
      ],
    );
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final movements = _filteredMovements;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.darkBlue,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Stock Movement',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'RR Enterprises • Inventory Operations',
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
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newMovement,
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('New Movement'),
      ),
      body: Column(
        children: [
          _buildBanner(),
          _buildSummary(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search product, movement or reference',
                prefixIcon: const Icon(Icons.search_rounded),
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
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Movement History',
                    style: TextStyle(
                      color: AppTheme.darkBlue,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${movements.length} records',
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
                : movements.isEmpty
                ? _buildEmptyState()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    itemCount: movements.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: 11),
                    itemBuilder: (context, index) =>
                        _buildMovementCard(movements[index]),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFD6E8FA),
        selectedIndex: 2,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              context.go('/logistics');
              break;
            case 1:
              context.go('/logistics/inventory');
              break;
            case 2:
              break;
            case 3:
              context.go('/logistics/exceptions');
              break;
          }
        },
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
            selectedIcon: Icon(Icons.swap_horiz_rounded),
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
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryBlue, AppTheme.darkBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(19),
      ),
      child: const Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: Color(0x33FFFFFF),
            child: Icon(
              Icons.swap_horiz_rounded,
              color: Colors.white,
              size: 31,
            ),
          ),
          SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stock Movement Centre',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Review incoming and outgoing inventory transactions.',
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
      _MovementMetric(
        title: 'Stock In',
        value: '+$_totalIn',
        icon: Icons.south_west_rounded,
        color: Colors.teal,
      ),
      _MovementMetric(
        title: 'Stock Out',
        value: '-$_totalOut',
        icon: Icons.north_east_rounded,
        color: Colors.deepOrange,
      ),
      _MovementMetric(
        title: 'Today',
        value: '$_todayCount',
        icon: Icons.today_rounded,
        color: AppTheme.primaryBlue,
      ),
    ];

    return SizedBox(
      height: 105,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        scrollDirection: Axis.horizontal,
        itemCount: metrics.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final metric = metrics[index];

          return Container(
            width: 145,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(metric.icon, color: metric.color, size: 20),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        metric.value,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: metric.color,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  metric.title,
                  style: const TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 12,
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
    const filters = ['All', 'Stock In', 'Stock Out'];

    return SizedBox(
      height: 45,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final selected = _filter == filter;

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
              setState(() => _filter = filter);
            },
          );
        },
      ),
    );
  }

  Widget _buildMovementCard(_Movement movement) {
    final isIn = movement.type == MovementType.stockIn;
    final color = isIn ? Colors.teal : Colors.deepOrange;
    final background = color.withValues(alpha: 0.09);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: () => _showDetails(movement),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isIn
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded,
                      color: color,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          movement.product,
                          style: const TextStyle(
                            color: AppTheme.darkBlue,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${movement.id} • ${movement.productId}',
                          style: const TextStyle(
                            color: AppTheme.mutedGray,
                            fontSize: 10,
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
                      color: background,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      isIn ? 'Stock In' : 'Stock Out',
                      style: TextStyle(
                        color: color,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    size: 17,
                    color: AppTheme.mutedGray,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Quantity',
                    style: TextStyle(
                      color: AppTheme.mutedGray,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${isIn ? '+' : '-'}${movement.quantity} units',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.receipt_long_outlined,
                    size: 16,
                    color: AppTheme.mutedGray,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ref: ${movement.reference}',
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: AppTheme.mutedGray,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      _formatDate(movement.date),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.notes_rounded,
                    size: 16,
                    color: AppTheme.mutedGray,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      movement.note,
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const Text(
                    'Details',
                    style: TextStyle(
                      color: AppTheme.primaryBlue,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(width: 3),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.primaryBlue,
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 58,
              color: AppTheme.primaryBlue,
            ),
            SizedBox(height: 14),
            Text(
              'No movements found',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkBlue,
              ),
            ),
            SizedBox(height: 7),
            Text(
              'Try changing your search or filter.',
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

class _Movement {
  final String id;
  final String product;
  final String productId;
  final MovementType type;
  final int quantity;
  final String reference;
  final String note;
  final DateTime date;

  const _Movement({
    required this.id,
    required this.product,
    required this.productId,
    required this.type,
    required this.quantity,
    required this.reference,
    required this.note,
    required this.date,
  });
}

class _MovementMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _MovementMetric({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });
}
