import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';

class ReplenishmentScreen extends StatefulWidget {
  const ReplenishmentScreen({super.key});

  @override
  State<ReplenishmentScreen> createState() => _ReplenishmentScreenState();
}

class _ReplenishmentScreenState extends State<ReplenishmentScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _selectedFilter = 'All';

  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Replenishment requests are Sales Orders whose customer is an
  /// entrepreneur's customer: Draft = Pending, submitted = Approved,
  /// Completed = Delivered, Cancelled = Rejected.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entrepreneurs = await RrApi.entrepreneurs(refresh: true);
      final byCustomer = {
        for (final e in entrepreneurs)
          if (str(e['customer']).isNotEmpty) str(e['customer']): e,
      };
      if (byCustomer.isEmpty) {
        if (mounted) setState(() => _requests = []);
        return;
      }
      final rows = await RrApi.all(
        Doctypes.salesOrder,
        filters: [
          ['customer', 'in', byCustomer.keys.toList()],
        ],
        sortBy: 'transaction_date',
        sortOrder: 'desc',
      );
      final results = await Future.wait([
        RrApi.documents(Doctypes.salesOrder, rows),
        RrApi.stockByItem(),
      ]);
      final docs = results[0] as List<Map<String, dynamic>>;
      final stock = results[1] as Map<String, num>;
      if (!mounted) return;
      setState(() {
        _requests = docs.map((d) {
          final e = byCustomer[str(d['customer'])] ?? const {};
          final items = (d['items'] as List? ?? const []).whereType<Map>();
          final shortItems = items
              .where((i) => toNum(i['qty']) > (stock[str(i['item_code'])] ?? 0))
              .map((i) => str(i['item_code']))
              .toList();
          return <String, dynamic>{
            'id': str(d['name']),
            'entrepreneur': str(e['full_name'], str(d['customer'])),
            'entrepreneurId': str(e['name'], '-'),
            'location': str(e['city'], 'Not available'),
            'date': fmtDate(d['transaction_date']),
            'requestedKits': fmtQty(d['total_qty']),
            'amount': fmtMoney(d['grand_total']),
            'status': _appStatus(d),
            'reason': str(d['remarks'], 'No remarks'),
            'items': items
                .map((i) =>
                    '${str(i['item_name'], str(i['item_code']))} × ${fmtQty(i['qty'])} '
                    '(in stock ${fmtQty(stock[str(i['item_code'])] ?? 0)})')
                .join('\n'),
            'shortItems': shortItems,
          };
        }).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static String _appStatus(Map<String, dynamic> d) {
    final docstatus = toInt(d['docstatus']);
    if (docstatus == 0) return 'Pending';
    if (docstatus == 2 || d['status'] == 'Cancelled') return 'Rejected';
    if (d['status'] == 'Completed' || toNum(d['per_delivered']) >= 100) {
      return 'Delivered';
    }
    return 'Approved';
  }

  final List<String> _filters = [
    'All',
    'Pending',
    'Approved',
    'Rejected',
    'Delivered',
  ];

  List<Map<String, dynamic>> get _filteredRequests {
    final query = _searchController.text.trim().toLowerCase();

    return _requests.where((request) {
      final matchesSearch =
          request['id'].toString().toLowerCase().contains(query) ||
          request['entrepreneur'].toString().toLowerCase().contains(query) ||
          request['entrepreneurId'].toString().toLowerCase().contains(query);

      final matchesFilter =
          _selectedFilter == 'All' || request['status'] == _selectedFilter;

      return matchesSearch && matchesFilter;
    }).toList();
  }

  int _countByStatus(String status) {
    return _requests.where((request) => request['status'] == status).length;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final requests = _filteredRequests;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Replenishment Requests',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildSummaryCards(),
            const SizedBox(height: 22),
            const Text(
              'Stock Requests',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Color(0xFF17171A),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '${requests.length} request${requests.length == 1 ? '' : 's'} found',
              style: const TextStyle(color: Color(0xFF707070), fontSize: 13),
            ),
            const SizedBox(height: 16),
            _buildSearchField(),
            const SizedBox(height: 14),
            _buildFilters(),
            const SizedBox(height: 18),
            if (_loading || _error != null)
              ApiStateView(
                loading: _loading,
                error: _error,
                onRetry: _load,
                child: const SizedBox.shrink(),
              )
            else if (requests.isEmpty)
              _buildEmptyState()
            else
              ...requests.map(
                (request) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildRequestCard(request),
                ),
              ),
            const SizedBox(height: 20),
          ],
        ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 3,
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

  Widget _buildSummaryCards() {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.75,
      children: [
        _summaryCard(
          'Total Requests',
          _requests.length.toString(),
          Icons.assignment_outlined,
          AppTheme.primaryBlue,
        ),
        _summaryCard(
          'Pending',
          _countByStatus('Pending').toString(),
          Icons.schedule,
          Colors.orange,
        ),
        _summaryCard(
          'Approved',
          _countByStatus('Approved').toString(),
          Icons.check_circle_outline,
          Colors.green,
        ),
        _summaryCard(
          'Rejected',
          _countByStatus('Rejected').toString(),
          Icons.cancel_outlined,
          Colors.red,
        ),
      ],
    );
  }

  Widget _summaryCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE8ECF3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 21),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF707070),
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w700,
              color: Color(0xFF17171A),
            ),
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
        hintText: 'Search request ID or entrepreneur',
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
              onSelected: (_) {
                setState(() {
                  _selectedFilter = filter;
                });
              },
              selectedColor: AppTheme.darkBlue,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? Colors.white : const Color(0xFF555555),
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
              side: BorderSide(
                color: selected ? AppTheme.darkBlue : const Color(0xFFE0E5ED),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              showCheckmark: false,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRequestCard(Map<String, dynamic> request) {
    return InkWell(
      onTap: () => _showRequestDetails(request),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE8ECF3)),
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
                    color: AppTheme.primaryBlue.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    color: AppTheme.primaryBlue,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request['id'].toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        request['entrepreneur'].toString(),
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF555555),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        request['entrepreneurId'].toString(),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF858585),
                        ),
                      ),
                    ],
                  ),
                ),
                _statusBadge(request['status'].toString()),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 13),
              child: Divider(height: 1, color: Color(0xFFEDF0F5)),
            ),
            Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 15,
                  color: Color(0xFF707070),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    request['date'].toString(),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF707070),
                    ),
                  ),
                ),
                Text(
                  '${request['requestedKits']} units requested',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF555555),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Order value: ${request['amount']}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF707070),
                    ),
                  ),
                ),
                const Text(
                  'View details',
                  style: TextStyle(
                    color: AppTheme.primaryBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 3),
                const Icon(
                  Icons.arrow_forward_ios,
                  size: 12,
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
      case 'Pending':
        color = Colors.orange;
        break;
      case 'Approved':
        color = Colors.green;
        break;
      case 'Rejected':
        color = Colors.red;
        break;
      case 'Delivered':
        color = AppTheme.primaryBlue;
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
            'No requests found',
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

  void _showRequestDetails(Map<String, dynamic> request) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.85,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Request Details',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  request['id'].toString(),
                  style: const TextStyle(
                    color: AppTheme.primaryBlue,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _statusBadge(request['status'].toString()),
                ),
                const SizedBox(height: 22),
                _detailRow('Entrepreneur', request['entrepreneur'].toString()),
                _detailRow(
                  'Entrepreneur ID',
                  request['entrepreneurId'].toString(),
                ),
                _detailRow('Location', request['location'].toString()),
                _detailRow('Request date', request['date'].toString()),
                _detailRow(
                  'Requested quantity',
                  '${request['requestedKits']} units',
                ),
                _detailRow('Order value', request['amount'].toString()),
                const SizedBox(height: 4),
                const Text(
                  'Items',
                  style: TextStyle(color: Color(0xFF707070), fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  request['items'].toString(),
                  style: const TextStyle(fontSize: 13, height: 1.5),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Remarks',
                  style: TextStyle(color: Color(0xFF707070), fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  request['reason'].toString(),
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF17171A),
                  ),
                ),
                const SizedBox(height: 22),
                if (request['status'] == 'Pending') ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Colors.red),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _rejectRequest(request);
                          },
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.darkBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _approveRequest(request);
                          },
                          child: const Text('Approve'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF707070), fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Color(0xFF17171A),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Approve submits the draft Sales Order.
  Future<void> _approveRequest(Map<String, dynamic> request) async {
    final short = (request['shortItems'] as List).cast<String>();
    if (short.isNotEmpty) {
      showMessage(
        context,
        'Not enough stock for ${short.join(', ')} to approve this request.',
      );
      return;
    }
    final ok = await confirmAction(
      context,
      title: 'Approve request',
      message: 'Submit Sales Order ${request['id']}?',
      confirm: 'Approve',
    );
    if (!ok || !mounted) return;
    final done = await runWithProgress(
      context,
      () => RrApi.docs.submitDocument(Doctypes.salesOrder, request['id'].toString()),
      success: '${request['id']} approved successfully.',
    );
    if (done != null) _load();
  }

  /// Reject deletes the draft Sales Order.
  Future<void> _rejectRequest(Map<String, dynamic> request) async {
    final ok = await confirmAction(
      context,
      title: 'Reject request',
      message: 'This deletes draft Sales Order ${request['id']}.',
      confirm: 'Reject',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final done = await runWithProgress(
      context,
      () async {
        await RrApi.docs.deleteDocument(Doctypes.salesOrder, request['id'].toString());
        return true;
      },
      success: '${request['id']} rejected.',
    );
    if (done != null) _load();
  }
}
