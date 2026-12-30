import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../services/api/rr_api.dart';
import '../../services/auth_service.dart';
import '../../services/delivery_service.dart';

enum DeliveryStatus {
  orderPlaced,
  packed,
  dispatched,
  awaitingConfirmation,
  delivered,
}

class _DeliveryOrder {
  final DeliveryRecord record;
  final String id;
  final String entrepreneur;
  final String phone;
  final String address;
  final String kitName;
  final num quantity;
  final DateTime createdAt;
  DeliveryStatus status;
  String recipientName = '';
  String deliveryNote = '';

  _DeliveryOrder(this.record)
      : id = record.deliveryNote == null
            ? record.id
            : '${record.id} • ${record.deliveryNote}',
        entrepreneur = record.name,
        phone = record.phone,
        address = record.address,
        kitName = record.items.isEmpty ? 'Order items' : record.items.join(', '),
        quantity = record.quantity,
        createdAt = record.date,
        status = _statusFor(record.stage) {
    // Notes: optional first line "Recipient: <name>", then free text.
    final lines = record.info.notes.split('\n');
    if (lines.isNotEmpty && lines.first.startsWith('Recipient: ')) {
      recipientName = lines.first.substring(11).trim();
      deliveryNote = lines.skip(1).join('\n').trim();
    } else {
      deliveryNote = record.info.notes;
    }
  }

  static DeliveryStatus _statusFor(String stage) {
    switch (stage) {
      case DeliveryStage.orderPlaced:
        return DeliveryStatus.orderPlaced;
      case DeliveryStage.packed:
        return DeliveryStatus.packed;
      case DeliveryStage.awaiting:
        return DeliveryStatus.awaitingConfirmation;
      case DeliveryStage.delivered:
        return DeliveryStatus.delivered;
      default:
        return DeliveryStatus.dispatched;
    }
  }
}

class LogisticsDashboardScreen extends StatefulWidget {
  const LogisticsDashboardScreen({super.key});

  @override
  State<LogisticsDashboardScreen> createState() =>
      _LogisticsDashboardScreenState();
}

class _LogisticsDashboardScreenState
    extends State<LogisticsDashboardScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _selectedFilter = 'All';

  List<_DeliveryOrder> _orders = [];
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
      final records = await DeliveryService.load();
      if (!mounted) return;
      setState(() => _orders = records.map(_DeliveryOrder.new).toList());
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Invoice number + proof needed to create the Delivery Note.
  Future<(String, String)?> _askInvoice(_DeliveryOrder order) async {
    final invoice = TextEditingController();
    String? attachment;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Pack ${order.id}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'A Delivery Note is created from this order. Enter the invoice number and attach the invoice proof.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: invoice,
                decoration: const InputDecoration(
                  labelText: 'Invoice number',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final url = await pickAndUploadFile(dialogContext);
                  if (url != null) setDialogState(() => attachment = url);
                },
                icon: Icon(attachment == null ? Icons.attach_file : Icons.check_circle,
                    color: attachment == null ? null : Colors.green),
                label: Text(attachment == null
                    ? 'Attach invoice proof'
                    : attachment!.split('/').last),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (invoice.text.trim().isEmpty || attachment == null) {
                  showMessage(dialogContext, 'Invoice number and proof are required.');
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    final number = invoice.text.trim();
    invoice.dispose();
    return ok == true ? (number, attachment!) : null;
  }

  int _count(DeliveryStatus status) =>
      _orders.where((order) => order.status == status).length;

  int get _activeOrders => _orders
      .where((order) => order.status != DeliveryStatus.delivered)
      .length;

  List<_DeliveryOrder> get _filteredOrders {
    final query = _searchController.text.trim().toLowerCase();

    return _orders.where((order) {
      final matchesSearch = query.isEmpty ||
          order.id.toLowerCase().contains(query) ||
          order.entrepreneur.toLowerCase().contains(query) ||
          order.address.toLowerCase().contains(query);

      final matchesFilter = switch (_selectedFilter) {
        'Pending' =>
          order.status == DeliveryStatus.orderPlaced ||
              order.status == DeliveryStatus.packed,
        'Packed' => order.status == DeliveryStatus.packed,
        'Dispatched' => order.status == DeliveryStatus.dispatched,
        'Awaiting' => order.status == DeliveryStatus.awaitingConfirmation,
        'Delivered' => order.status == DeliveryStatus.delivered,
        _ => true,
      };

      return matchesSearch && matchesFilter;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _statusLabel(DeliveryStatus status) {
    switch (status) {
      case DeliveryStatus.orderPlaced:
        return 'Order Placed';
      case DeliveryStatus.packed:
        return 'Packed';
      case DeliveryStatus.dispatched:
        return 'Dispatched';
      case DeliveryStatus.awaitingConfirmation:
        return 'Awaiting Confirmation';
      case DeliveryStatus.delivered:
        return 'Delivered';
    }
  }

  Color _statusColor(DeliveryStatus status) {
    switch (status) {
      case DeliveryStatus.orderPlaced:
        return Colors.orange.shade800;
      case DeliveryStatus.packed:
        return AppTheme.primaryBlue;
      case DeliveryStatus.dispatched:
        return Colors.teal.shade700;
      case DeliveryStatus.awaitingConfirmation:
        return Colors.deepPurple;
      case DeliveryStatus.delivered:
        return Colors.green.shade700;
    }
  }

  IconData _statusIcon(DeliveryStatus status) {
    switch (status) {
      case DeliveryStatus.orderPlaced:
        return Icons.receipt_long_outlined;
      case DeliveryStatus.packed:
        return Icons.inventory_2_outlined;
      case DeliveryStatus.dispatched:
        return Icons.local_shipping_outlined;
      case DeliveryStatus.awaitingConfirmation:
        return Icons.hourglass_top_rounded;
      case DeliveryStatus.delivered:
        return Icons.check_circle_outline;
    }
  }

  Future<void> _updateStatus(_DeliveryOrder order) async {
    // Logistics can move an order forward only to these statuses.
    // Delivery confirmation must be done by the entrepreneur.
    final DeliveryStatus target;

    switch (order.status) {
      case DeliveryStatus.orderPlaced:
        target = DeliveryStatus.packed;
        break;
      case DeliveryStatus.packed:
        target = DeliveryStatus.dispatched;
        break;
      case DeliveryStatus.dispatched:
        target = DeliveryStatus.awaitingConfirmation;
        break;
      case DeliveryStatus.awaitingConfirmation:
      case DeliveryStatus.delivered:
        return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Update ${order.id}?'),
        content: Text(
          'Change this order to "${_statusLabel(target)}"? '
          'Confirm after completing the corresponding action.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    if (target == DeliveryStatus.packed) {
      final invoice = await _askInvoice(order);
      if (invoice == null || !mounted) return;
      final dn = await runWithProgress(
        context,
        () => order.record.createNote(
          invoiceNo: invoice.$1,
          invoiceAttachment: invoice.$2,
        ),
      );
      if (dn != null && mounted) {
        showMessage(context, '${order.id}: Packed ($dn)');
        _load();
      }
      return;
    }
    final stage = target == DeliveryStatus.dispatched
        ? DeliveryStage.dispatched
        : DeliveryStage.awaiting;
    final done = await runWithProgress(context, () async {
      await order.record.setStage(stage);
      return true;
    }, success: '${order.id}: ${_statusLabel(target)}');
    if (done != null) _load();
  }

  Future<void> _editNotes(_DeliveryOrder order) async {
    final recipientController =
        TextEditingController(text: order.recipientName);
    final noteController =
        TextEditingController(text: order.deliveryNote);

    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Notes • ${order.id}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: recipientController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Recipient name (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: noteController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Delivery note (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Notes do not mark an order as delivered. '
                  'The recipient must confirm receipt separately.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      );

      if (saved == true && mounted) {
        if (order.record.deliveryNote == null) {
          showMessage(context, 'Pack the order first; notes are saved on its Delivery Note.');
          return;
        }
        final recipient = recipientController.text.trim();
        final note = noteController.text.trim();
        final notes = [
          if (recipient.isNotEmpty) 'Recipient: $recipient',
          if (note.isNotEmpty) note,
        ].join('\n');
        final done = await runWithProgress(context, () async {
          await order.record.setStage(order.record.stage, notes: notes);
          return true;
        }, success: 'Notes saved.');
        if (done != null) _load();
      }
    } finally {
      recipientController.dispose();
      noteController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = _filteredOrders;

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
              'RR Enterprises',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Text(
              'Logistics & Inventory Management',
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
          IconButton(
            tooltip: 'Log out',
            onPressed: () async {
              await AuthService.instance.logout();
              if (context.mounted) context.go('/login');
            },
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildWelcomeHeader(),
            _buildSummaryCards(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search order, entrepreneur or area',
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
                      'Delivery Orders',
                      style: TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '${orders.length} orders',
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
                  : orders.isEmpty
                  ? _buildEmptyState()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: orders.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) =>
                          _buildOrderCard(orders[index]),
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFD6E8FA),
        selectedIndex: 0,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              setState(() => _selectedFilter = 'All');
              break;
            case 1:
              context.go('/logistics/inventory');
              break;
            case 2:
              context.go('/logistics/stock-movement');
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

  Widget _buildWelcomeHeader() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryBlue, AppTheme.darkBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        children: [
          CircleAvatar(
            radius: 29,
            backgroundColor: Color(0x33FFFFFF),
            child: Icon(
              Icons.local_shipping_outlined,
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
                  'Logistics Operations',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Manage orders, packing, dispatch and stock movement.',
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

  Widget _buildSummaryCards() {
    final metrics = [
      _Metric(
        title: 'Active Orders',
        count: _activeOrders,
        icon: Icons.pending_actions_outlined,
        color: AppTheme.primaryBlue,
      ),
      _Metric(
        title: 'To Pack',
        count: _count(DeliveryStatus.orderPlaced),
        icon: Icons.inventory_2_outlined,
        color: Colors.orange.shade800,
      ),
      _Metric(
        title: 'In Progress',
        count: _count(DeliveryStatus.packed) +
            _count(DeliveryStatus.dispatched),
        icon: Icons.local_shipping_outlined,
        color: Colors.teal.shade700,
      ),
      _Metric(
        title: 'Awaiting Receipt',
        count: _count(DeliveryStatus.awaitingConfirmation),
        icon: Icons.hourglass_top_rounded,
        color: Colors.deepPurple,
      ),
    ];

    return SizedBox(
      height: 112,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        scrollDirection: Axis.horizontal,
        itemCount: metrics.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final metric = metrics[index];

          return Container(
            width: 148,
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
                    Text(
                      '${metric.count}',
                      style: TextStyle(
                        color: metric.color,
                        fontSize: 23,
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
    const filters = [
      'All',
      'Pending',
      'Packed',
      'Dispatched',
      'Awaiting',
      'Delivered',
    ];

    return SizedBox(
      height: 46,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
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
            onSelected: (_) => setState(() => _selectedFilter = filter),
          );
        },
      ),
    );
  }

  Widget _buildOrderCard(_DeliveryOrder order) {
    final color = _statusColor(order.status);

    final canAdvance = order.status == DeliveryStatus.orderPlaced ||
        order.status == DeliveryStatus.packed ||
        order.status == DeliveryStatus.dispatched;

    final actionLabel = switch (order.status) {
      DeliveryStatus.orderPlaced => 'Mark Packed',
      DeliveryStatus.packed => 'Mark Dispatched',
      DeliveryStatus.dispatched => 'Await Confirmation',
      DeliveryStatus.awaitingConfirmation => '',
      DeliveryStatus.delivered => '',
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.id,
                  style: const TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _statusIcon(order.status),
                        color: color,
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          _statusLabel(order.status),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          _detail(Icons.person_outline, order.entrepreneur, strong: true),
          const SizedBox(height: 10),
          _detail(Icons.location_on_outlined, order.address),
          const SizedBox(height: 10),
          _detail(
            Icons.inventory_2_outlined,
            '${order.kitName} (${fmtQty(order.quantity)} units)',
          ),
          const SizedBox(height: 10),
          _detail(
            Icons.calendar_today_outlined,
            '${order.createdAt.day}/${order.createdAt.month}/${order.createdAt.year}',
          ),
          if (order.recipientName.isNotEmpty ||
              order.deliveryNote.isNotEmpty) ...[
            const SizedBox(height: 12),
            if (order.recipientName.isNotEmpty)
              Text('Recipient: ${order.recipientName}'),
            if (order.deliveryNote.isNotEmpty)
              Text('Note: ${order.deliveryNote}'),
          ],
          if (order.status == DeliveryStatus.awaitingConfirmation) ...[
            const SizedBox(height: 12),
            const Text(
              'Waiting for the recipient to confirm receipt. '
              'Logistics cannot mark this order as delivered.',
              style: TextStyle(color: Colors.deepPurple, fontSize: 12),
            ),
          ],
          const SizedBox(height: 15),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showOrderDetails(order),
                icon: const Icon(Icons.visibility_outlined, size: 17),
                label: const Text('Details'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.darkBlue,
                  minimumSize: const Size(0, 42),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _editNotes(order),
                icon: const Icon(Icons.notes_outlined, size: 17),
                label: Text(
                  order.deliveryNote.isEmpty &&
                          order.recipientName.isEmpty
                      ? 'Add Note'
                      : 'Edit Notes',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.darkBlue,
                  minimumSize: const Size(0, 42),
                ),
              ),
              if (canAdvance)
                ElevatedButton.icon(
                  onPressed: () => _updateStatus(order),
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: Text(actionLabel),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryBlue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 42),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detail(
    IconData icon,
    String text, {
    bool strong = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppTheme.mutedGray),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: strong ? AppTheme.black : AppTheme.mutedGray,
              fontSize: 12,
              fontWeight: strong ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showOrderDetails(_DeliveryOrder order) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Order ${order.id}',
                style: const TextStyle(
                  color: AppTheme.darkBlue,
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 18),
              _detail(Icons.person_outline, order.entrepreneur),
              const SizedBox(height: 12),
              _detail(Icons.phone_outlined, order.phone),
              const SizedBox(height: 12),
              _detail(Icons.location_on_outlined, order.address),
              const SizedBox(height: 12),
              _detail(
                Icons.inventory_2_outlined,
                '${order.kitName} (${fmtQty(order.quantity)} units)',
              ),
              const SizedBox(height: 18),
              const Text('Current status'),
              Chip(
                avatar: Icon(
                  _statusIcon(order.status),
                  color: _statusColor(order.status),
                ),
                label: Text(_statusLabel(order.status)),
              ),
              const SizedBox(height: 14),
              Text(
                'No GPS tracking is used. Status is saved on the ERP '
                'Delivery Note (${order.record.deliveryNote ?? 'created when packed'}).',
                style: const TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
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

  Widget _buildEmptyState() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.local_shipping_outlined,
              size: 60,
              color: AppTheme.primaryBlue,
            ),
            SizedBox(height: 14),
            Text(
              'No delivery orders found',
              style: TextStyle(
                color: AppTheme.darkBlue,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 7),
            Text(
              'Try another filter or search term.',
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

class _Metric {
  final String title;
  final int count;
  final IconData icon;
  final Color color;

  const _Metric({
    required this.title,
    required this.count,
    required this.icon,
    required this.color,
  });
}