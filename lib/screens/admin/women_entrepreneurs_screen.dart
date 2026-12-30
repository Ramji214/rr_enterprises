import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/registration_api.dart';

class WomenEntrepreneursScreen extends StatefulWidget {
  const WomenEntrepreneursScreen({super.key});

  @override
  State<WomenEntrepreneursScreen> createState() =>
      _WomenEntrepreneursScreenState();
}

class _WomenEntrepreneursScreenState extends State<WomenEntrepreneursScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _selectedFilter = 'All';

  List<_Entrepreneur> _entrepreneurs = [];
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
      final docs = await RrApi.entrepreneurs(refresh: true);
      final customers = docs
          .map((d) => str(d['customer']))
          .where((c) => c.isNotEmpty)
          .toList();
      var orders = <Map<String, dynamic>>[];
      var invoices = <Map<String, dynamic>>[];
      if (customers.isNotEmpty) {
        final results = await Future.wait([
          RrApi.all(Doctypes.salesOrder, filters: [
            ['customer', 'in', customers],
            ['docstatus', '=', 1],
          ]),
          RrApi.all(Doctypes.salesInvoice, filters: [
            ['customer', 'in', customers],
            ['docstatus', '=', 1],
          ]),
        ]);
        orders = results[0];
        invoices = results[1];
      }
      if (!mounted) return;
      setState(() {
        _entrepreneurs = docs.map((d) {
          final customer = str(d['customer']);
          final mine = orders.where((o) => o['customer'] == customer && customer.isNotEmpty);
          final due = invoices
              .where((i) => i['customer'] == customer && customer.isNotEmpty)
              .fold<num>(0, (sum, i) => sum + toNum(i['outstanding_amount']));
          return _Entrepreneur.fromDoc(
            d,
            orders: mine.length,
            purchased: mine.fold<num>(0, (sum, o) => sum + toNum(o['grand_total'])),
            due: due,
          );
        }).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approve(_Entrepreneur e) async {
    final done = await runWithProgress(context, () async {
      await RegistrationApi.instance.approve(e.id);
      return true;
    }, success: '${e.name} approved');
    if (done != null) _load();
  }

  Future<void> _reject(_Entrepreneur e) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Reject ${e.name}?'),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Reason (optional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    final text = reason.text;
    reason.dispose();
    if (ok != true || !mounted) return;
    final done = await runWithProgress(context, () async {
      await RegistrationApi.instance.reject(e.id, reason: text);
      return true;
    }, success: '${e.name} rejected');
    if (done != null) _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_Entrepreneur> get _filteredEntrepreneurs {
    final query = _searchController.text.trim().toLowerCase();

    return _entrepreneurs.where((entrepreneur) {
      final matchesSearch =
          entrepreneur.name.toLowerCase().contains(query) ||
          entrepreneur.id.toLowerCase().contains(query) ||
          entrepreneur.location.toLowerCase().contains(query);

      final matchesFilter = switch (_selectedFilter) {
        'Active' => entrepreneur.status == 'Active',
        'Pending Approval' => entrepreneur.status == 'Pending Approval',
        _ => true,
      };

      return matchesSearch && matchesFilter;
    }).toList();
  }

  int get _activeCount =>
      _entrepreneurs.where((e) => e.status == 'Active').length;

  int get _pendingCount =>
      _entrepreneurs.where((e) => e.status == 'Pending Approval').length;

  void _showEntrepreneurDetails(_Entrepreneur entrepreneur) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _Avatar(initials: entrepreneur.initials, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entrepreneur.name,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            entrepreneur.id,
                            style: const TextStyle(color: AppTheme.mutedGray),
                          ),
                        ],
                      ),
                    ),
                    _StatusBadge(status: entrepreneur.status),
                  ],
                ),
                const SizedBox(height: 22),
                _DetailRow(
                  icon: Icons.location_on_outlined,
                  label: 'Location',
                  value: entrepreneur.location,
                ),
                _DetailRow(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: entrepreneur.phone,
                ),
                _DetailRow(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: entrepreneur.email,
                ),
                _DetailRow(
                  icon: Icons.receipt_long_outlined,
                  label: 'Confirmed orders',
                  value: '${entrepreneur.orders}',
                ),
                _DetailRow(
                  icon: Icons.shopping_bag_outlined,
                  label: 'Purchased',
                  value: entrepreneur.purchased,
                ),
                _DetailRow(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Outstanding',
                  value: entrepreneur.due,
                ),
                _DetailRow(
                  icon: Icons.how_to_reg_outlined,
                  label: 'Registration',
                  value: entrepreneur.registration,
                ),
                const SizedBox(height: 18),
                if (entrepreneur.status == 'Pending Approval') ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _reject(entrepreneur);
                          },
                          icon: const Icon(Icons.close),
                          label: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _approve(entrepreneur);
                          },
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Approve'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(sheetContext);
                        await context.push(
                          '/admin/entrepreneur-profile',
                          extra: <String, dynamic>{
                            'id': entrepreneur.id,
                            'name': entrepreneur.name,
                            'location': entrepreneur.location,
                            'phone': entrepreneur.phone,
                            'email': entrepreneur.email,
                            'status': entrepreneur.status,
                          },
                        );
                        if (mounted) _load();
                      },
                      icon: const Icon(Icons.person_outline),
                      label: const Text('View Full Profile'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openNewEntrepreneurForm() async {
    await context.push('/admin/new-entrepreneur');
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredEntrepreneurs;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _buildHeader()),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _buildPageHeading(),
                  const SizedBox(height: 18),
                  _buildSummaryCard(),
                  const SizedBox(height: 22),
                  _buildSearchField(),
                  const SizedBox(height: 14),
                  _buildFilters(),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Entrepreneur Directory',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.black,
                          ),
                        ),
                      ),

                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_loading || _error != null)
                    ApiStateView(
                      loading: _loading,
                      error: _error,
                      onRetry: _load,
                      child: const SizedBox.shrink(),
                    )
                  else if (filtered.isEmpty)
                    _buildEmptyState()
                  else
                    ...filtered.map(
                      (entrepreneur) => Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: _EntrepreneurCard(
                          entrepreneur: entrepreneur,
                          onTap: () => _showEntrepreneurDetails(entrepreneur),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  _buildAddButton(),
                  const SizedBox(height: 16),
                  _buildFooter(),
                  const SizedBox(height: 18),
                ]),
              ),
            ),
          ],
        ),
        ),
      ),
      bottomNavigationBar: _buildBottomNavigation(),
    );
  }

  Widget _buildHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppTheme.primaryBlue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.groups_rounded,
              color: AppTheme.darkBlue,
              size: 26,
            ),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAMANAPERN SHAKTI',
                  style: TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'RR Enterprises • Admin',
                  style: TextStyle(color: AppTheme.mutedGray, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dashboard',
            onPressed: () => context.go('/admin'),
            icon: const Icon(Icons.dashboard_outlined),
          ),
          IconButton(
            tooltip: 'Admin modules',
            onPressed: _showModules,
            icon: const Icon(Icons.menu_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildPageHeading() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: const BoxDecoration(
                color: Color(0xFF219653),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'OPERATIONS COMMAND • RR ENTERPRISES',
                style: TextStyle(
                  color: AppTheme.darkBlue,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            const Icon(
              Icons.verified_user_outlined,
              color: AppTheme.mutedGray,
              size: 17,
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Women Entrepreneurs',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w800,
            color: AppTheme.darkBlue,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Registered members and business activity',
          style: TextStyle(fontSize: 13, color: AppTheme.mutedGray),
        ),
      ],
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF082E65), Color(0xFF229BF4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.groups_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Registered',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                SizedBox(height: 4),
                Text(
                  'Women Entrepreneurs',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${_entrepreneurs.length}',
            style: const TextStyle(
              color: Color(0xFFFFE36E),
              fontSize: 34,
              fontWeight: FontWeight.w900,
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
        hintText: 'Search by ID, name, or location...',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE0E5EC)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE0E5EC)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.primaryBlue, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildFilters() {
    final filters = [
      ('All', _entrepreneurs.length),
      ('Active', _activeCount),
      ('Pending Approval', _pendingCount),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((filter) {
          final selected = _selectedFilter == filter.$1;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text('${filter.$1} (${filter.$2})'),
              selected: selected,
              onSelected: (_) {
                setState(() => _selectedFilter = filter.$1);
              },
              selectedColor: AppTheme.darkBlue,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppTheme.black,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              side: BorderSide(
                color: selected ? AppTheme.darkBlue : const Color(0xFFE0E5EC),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE9ECF2)),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.person_search_rounded,
            size: 42,
            color: AppTheme.mutedGray,
          ),
          SizedBox(height: 12),
          Text(
            'No entrepreneurs found',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          SizedBox(height: 6),
          Text(
            'Try another search or status filter.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.mutedGray, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildAddButton() {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: _openNewEntrepreneurForm,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add Entrepreneur'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.darkBlue,
          side: const BorderSide(color: AppTheme.primaryBlue),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE9ECF2)),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline_rounded, color: AppTheme.mutedGray, size: 19),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Live from the ERP Entrepreneur records. Purchased and outstanding come from confirmed Sales Orders and Sales Invoices of the linked customer.',
              style: TextStyle(color: AppTheme.mutedGray, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation() {
    return NavigationBar(
      selectedIndex: 1,
      backgroundColor: Colors.white,
      indicatorColor: AppTheme.primaryBlue.withValues(alpha: 0.12),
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
            _showModules();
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
          icon: Icon(Icons.groups_outlined),
          selectedIcon: Icon(Icons.groups_rounded),
          label: 'Women',
        ),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          selectedIcon: Icon(Icons.receipt_long_rounded),
          label: 'Orders',
        ),
        NavigationDestination(
          icon: Icon(Icons.autorenew_rounded),
          label: 'Requests',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_rounded),
          label: 'Modules',
        ),
      ],
    );
  }

  void _showModules() {
    final modules = [
      ('Orders', '/admin/orders', Icons.receipt_long_rounded),
      ('Replenishments', '/admin/replenishments', Icons.autorenew_rounded),
      ('Inventory', '/admin/inventory', Icons.inventory_2_rounded),
      ('Kit Management', '/admin/kits', Icons.widgets_rounded),
      ('Logistics', '/admin/logistics', Icons.local_shipping_rounded),
      ('Reports', '/admin/reports', Icons.bar_chart_rounded),
      ('Notifications', '/admin/notifications', Icons.notifications_outlined),
      ('Settings', '/admin/settings', Icons.settings_rounded),
      ('Admin Profile', '/admin/profile', Icons.account_circle_rounded),
    ];

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Admin Modules',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                ),
              ),
              ...modules.map(
                (module) => ListTile(
                  leading: Icon(module.$3, color: AppTheme.darkBlue),
                  title: Text(module.$1),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.go(module.$2);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Entrepreneur {
  final String id;
  final String name;
  final String location;
  final String initials;
  final String status;
  final String registration;
  final int orders;
  final String purchased;
  final String due;
  final String phone;
  final String email;

  const _Entrepreneur({
    required this.id,
    required this.name,
    required this.location,
    required this.initials,
    required this.status,
    required this.registration,
    required this.orders,
    required this.purchased,
    required this.due,
    required this.phone,
    required this.email,
  });

  factory _Entrepreneur.fromDoc(
    Map<String, dynamic> d, {
    required int orders,
    required num purchased,
    required num due,
  }) {
    final name = str(d['full_name'], str(d['name']));
    final registration = str(d['registration_status'], 'Approved');
    final pending = registration == 'Approval Pending' ||
        registration == 'Email Verification Pending';
    final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = words.isEmpty
        ? '?'
        : words.take(2).map((w) => w[0].toUpperCase()).join();
    return _Entrepreneur(
      id: str(d['name']),
      name: name,
      location: str(d['city'], 'Not available'),
      initials: initials,
      status: pending ? 'Pending Approval' : str(d['status'], 'Active'),
      registration: registration,
      orders: orders,
      purchased: fmtMoneyCompact(purchased),
      due: fmtMoneyCompact(due),
      phone: str(d['mobile_no'], 'Not available'),
      email: str(d['email'], 'Not available'),
    );
  }
}

class _EntrepreneurCard extends StatelessWidget {
  final _Entrepreneur entrepreneur;
  final VoidCallback onTap;

  const _EntrepreneurCard({
    required this.entrepreneur,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: const Color(0xFFE5E9EF)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _Avatar(initials: entrepreneur.initials, size: 36),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          entrepreneur.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.darkBlue,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${entrepreneur.id} • ${entrepreneur.location}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppTheme.mutedGray,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 5),
                  _StatusBadge(status: entrepreneur.status),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _CompactMetric(
                      label: 'Orders',
                      value: '${entrepreneur.orders}',
                      icon: Icons.shopping_bag_outlined,
                    ),
                  ),
                  Expanded(
                    child: _CompactMetric(
                      label: 'Purchased',
                      value: entrepreneur.purchased,
                      icon: Icons.point_of_sale_rounded,
                    ),
                  ),
                  Expanded(
                    child: _CompactMetric(
                      label: 'Due',
                      value: entrepreneur.due,
                      icon: Icons.inventory_2_outlined,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.primaryBlue,
                    size: 19,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _CompactMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppTheme.primaryBlue),
        const SizedBox(width: 4),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$value ',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.darkBlue,
                  ),
                ),
                TextSpan(
                  text: label,
                  style: const TextStyle(
                    fontSize: 9,
                    color: AppTheme.mutedGray,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}


class _Avatar extends StatelessWidget {
  final String initials;
  final double size;

  const _Avatar({required this.initials, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppTheme.primaryBlue.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        initials,
        style: TextStyle(
          color: AppTheme.darkBlue,
          fontWeight: FontWeight.w900,
          fontSize: size * 0.30,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final isActive = status == 'Active';
    final background = isActive
        ? const Color(0xFFE0F7E8)
        : const Color(0xFFFFF1D6);
    final foreground = isActive
        ? const Color(0xFF176B35)
        : const Color(0xFF9A6700);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: foreground,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primaryBlue, size: 21),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppTheme.mutedGray, fontSize: 13),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
