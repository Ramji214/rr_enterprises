
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';

class EntrepreneurProfileScreen extends StatefulWidget {
  final String entrepreneurId;
  final String name;
  final String location;
  final String phone;
  final String email;
  final String status;
  final int kitsPurchased;
  final int kitsSold;
  final int currentStock;

  const EntrepreneurProfileScreen({
    super.key,
    this.entrepreneurId = '',
    this.name = 'Entrepreneur',
    this.location = 'Not available',
    this.phone = 'Not available',
    this.email = 'Not available',
    this.status = 'Active',
    this.kitsPurchased = 0,
    this.kitsSold = 0,
    this.currentStock = 0,
  });

  @override
  State<EntrepreneurProfileScreen> createState() =>
      _EntrepreneurProfileScreenState();
}

class _EntrepreneurProfileScreenState extends State<EntrepreneurProfileScreen> {
  Map<String, dynamic>? _doc;
  List<Map<String, dynamic>> _orders = [];
  num _outstanding = 0;
  bool _loading = true;
  Object? _error;

  String get entrepreneurId => str(_doc?['name'], widget.entrepreneurId);
  String get name => str(_doc?['full_name'], widget.name);
  String get location => str(_doc?['city'], widget.location);
  String get phone => str(_doc?['mobile_no'], widget.phone);
  String get email => str(_doc?['email'], widget.email);
  String get status {
    final reg = str(_doc?['registration_status']);
    if (reg == 'Approval Pending' || reg == 'Email Verification Pending') {
      return 'Pending Approval';
    }
    return str(_doc?['status'], widget.status);
  }

  List<Map<String, dynamic>> get _confirmed =>
      _orders.where((o) => toInt(o['docstatus']) == 1).toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.entrepreneurId.isEmpty) {
      setState(() {
        _loading = false;
        _error = const ApiException('No entrepreneur selected.');
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final doc = await RrApi.docs
          .getDocument(Doctypes.entrepreneur, widget.entrepreneurId);
      final customer = str(doc['customer']);
      var orders = <Map<String, dynamic>>[];
      num outstanding = 0;
      if (customer.isNotEmpty) {
        final results = await Future.wait([
          RrApi.all(Doctypes.salesOrder,
              filters: {'customer': customer},
              sortBy: 'transaction_date',
              sortOrder: 'desc'),
          RrApi.all(Doctypes.salesInvoice,
              filters: {'customer': customer, 'docstatus': 1}),
        ]);
        orders = results[0];
        outstanding = results[1]
            .fold<num>(0, (sum, i) => sum + toNum(i['outstanding_amount']));
      }
      if (!mounted) return;
      setState(() {
        _doc = doc;
        _orders = orders;
        _outstanding = outstanding;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _update(Map<String, dynamic> data, String success) async {
    final saved = await runWithProgress(
      context,
      () => RrApi.docs.updateDocument(Doctypes.entrepreneur, entrepreneurId, {
        ...data,
        'modified': _doc?['modified'],
      }),
      success: success,
    );
    if (saved != null) {
      RrApi.clearEntrepreneurCache();
      _load();
    }
  }

  Future<void> _manageAccount() async {
    final perms = (_doc?['permissions'] as Map?) ?? const {};
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in const ['Active', 'Inactive', 'Blocked'])
              ListTile(
                leading: Icon(
                  s == str(_doc?['status']) ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: AppTheme.primaryBlue,
                ),
                title: Text('Set status: $s'),
                enabled: perms['write'] == true && s != str(_doc?['status']),
                onTap: () => Navigator.pop(sheetContext, 'status:$s'),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: AppTheme.darkBlue),
              title: const Text('Edit contact details'),
              enabled: perms['write'] == true,
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red.shade700),
              title: Text('Delete entrepreneur',
                  style: TextStyle(color: Colors.red.shade700)),
              enabled: perms['delete'] == true,
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice.startsWith('status:')) {
      final value = choice.substring(7);
      await _update({'status': value}, 'Status set to $value');
    } else if (choice == 'edit') {
      await _editContact();
    } else if (choice == 'delete') {
      final ok = await confirmAction(
        context,
        title: 'Delete entrepreneur',
        message: 'Delete $name ($entrepreneurId)? This cannot be undone.',
        confirm: 'Delete',
        destructive: true,
      );
      if (!ok || !mounted) return;
      final done = await runWithProgress(context, () async {
        await RrApi.docs.deleteDocument(Doctypes.entrepreneur, entrepreneurId);
        return true;
      }, success: '$name deleted');
      if (done != null && mounted) {
        RrApi.clearEntrepreneurCache();
        context.pop();
      }
    }
  }

  Future<void> _editContact() async {
    final fields = {
      'mobile_no': 'Mobile number',
      'alternate_mobile_no': 'Alternate mobile',
      'email': 'Email',
      'address_line_1': 'Address line 1',
      'city': 'City',
      'state': 'State',
      'pincode': 'Pincode',
      'business_name': 'Business name',
    };
    final controllers = {
      for (final f in fields.keys) f: TextEditingController(text: str(_doc?[f])),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit contact details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in fields.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: controllers[e.key],
                    decoration: InputDecoration(labelText: e.value),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final data = {
      for (final e in controllers.entries) e.key: e.value.text.trim(),
    };
    for (final c in controllers.values) {
      c.dispose();
    }
    if (ok == true && mounted) await _update(data, 'Details saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: SafeArea(
        bottom: true,
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _buildHeader(context)),
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _buildBreadcrumb(),
                  const SizedBox(height: 18),
                  if (_loading || _error != null)
                    ApiStateView(
                      loading: _loading,
                      error: _error,
                      onRetry: _load,
                      child: const SizedBox.shrink(),
                    )
                  else ...[
                  _buildProfileCard(),
                  const SizedBox(height: 22),
                  _buildSectionTitle('Business Overview'),
                  const SizedBox(height: 12),
                  _buildBusinessMetrics(),
                  const SizedBox(height: 24),
                  _buildSectionTitle('Personal Information'),
                  const SizedBox(height: 12),
                  _buildInformationCard(),
                  const SizedBox(height: 24),
                  _buildSectionTitle('Account Management'),
                  const SizedBox(height: 12),
                  _buildAccountCard(context),
                  const SizedBox(height: 24),
                  _buildSectionTitle('Recent Orders'),
                  const SizedBox(height: 12),
                  _buildActivityCard(),
                  const SizedBox(height: 24),
                  _buildFooter(),
                  ],
                  const SizedBox(height: 20),
                ]),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 12),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.canPop()
                ? context.pop()
                : context.go('/admin/entrepreneurs'),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.primaryBlue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.person_rounded,
              color: AppTheme.darkBlue,
              size: 25,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAMANAPERN SHAKTI',
                  style: TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'RR Enterprises • Admin',
                  style: TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dashboard',
            onPressed: () => context.go('/admin'),
            icon: const Icon(Icons.dashboard_outlined),
          ),
        ],
      ),
    );
  }

  Widget _buildBreadcrumb() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.circle,
              size: 9,
              color: Color(0xFF219653),
            ),
            SizedBox(width: 8),
            Expanded(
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
          ],
        ),
        SizedBox(height: 20),
        Text(
          'Entrepreneur Profile',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w800,
            color: AppTheme.darkBlue,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'View profile details and business activity',
          style: TextStyle(
            fontSize: 13,
            color: AppTheme.mutedGray,
          ),
        ),
      ],
    );
  }

  Widget _buildProfileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF082E65), Color(0xFF229BF4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              _initials(name),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 27,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            entrepreneurId,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: status == 'Active'
                  ? const Color(0xFFD9FBE5)
                  : const Color(0xFFFFE9B5),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Text(
              status,
              style: TextStyle(
                color: status == 'Active'
                    ? const Color(0xFF176B35)
                    : const Color(0xFF8A5A00),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.location_on_outlined,
                color: Colors.white70,
                size: 18,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  location,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: AppTheme.black,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  Widget _buildBusinessMetrics() {
    return Row(
      children: [
        Expanded(
          child: _MetricCard(
            title: 'Orders',
            value: '${_confirmed.length}',
            icon: Icons.shopping_bag_outlined,
            color: AppTheme.primaryBlue,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MetricCard(
            title: 'Purchased',
            value: fmtMoneyCompact(_confirmed.fold<num>(
                0, (sum, o) => sum + toNum(o['grand_total']))),
            icon: Icons.point_of_sale_rounded,
            color: const Color(0xFF219653),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MetricCard(
            title: 'Outstanding',
            value: fmtMoneyCompact(_outstanding),
            icon: Icons.inventory_2_outlined,
            color: const Color(0xFFB7791F),
          ),
        ),
      ],
    );
  }

  Widget _buildInformationCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          _InfoRow(
            icon: Icons.badge_outlined,
            label: 'Entrepreneur ID',
            value: entrepreneurId,
          ),
          const Divider(height: 24),
          _InfoRow(
            icon: Icons.person_outline_rounded,
            label: 'Full Name',
            value: name,
          ),
          const Divider(height: 24),
          _InfoRow(
            icon: Icons.phone_outlined,
            label: 'Phone Number',
            value: phone,
          ),
          const Divider(height: 24),
          _InfoRow(
            icon: Icons.email_outlined,
            label: 'Email Address',
            value: email,
          ),
          const Divider(height: 24),
          _InfoRow(
            icon: Icons.location_on_outlined,
            label: 'Location',
            value: location,
          ),
          const Divider(height: 24),
          _InfoRow(
            icon: Icons.cake_outlined,
            label: 'Date of Birth',
            value: fmtDate(_doc?['date_of_birth']),
          ),
          const Divider(height: 24),
          _InfoRow(
            icon: Icons.link_rounded,
            label: 'Customer / Supplier',
            value: '${str(_doc?['customer'], '-')} / ${str(_doc?['supplier'], '-')}',
          ),
        ],
      ),
    );
  }

  Widget _buildAccountCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                color: AppTheme.primaryBlue,
                size: 22,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Account Status',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Current status: $status • Registration: ${str(_doc?['registration_status'], '-')}',
            style: const TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _manageAccount,
              icon: const Icon(Icons.manage_accounts_outlined),
              label: const Text('Manage Account'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.darkBlue,
                side: const BorderSide(
                  color: AppTheme.primaryBlue,
                ),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityCard() {
    final recent = _orders.take(5).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: recent.isEmpty
          ? const _ActivityRow(
              icon: Icons.shopping_bag_outlined,
              title: 'No orders yet',
              subtitle: 'Sales Orders for the linked customer appear here',
              color: Color(0xFF219653),
            )
          : Column(
              children: [
                for (final o in recent) ...[
                  _ActivityRow(
                    icon: Icons.receipt_long_outlined,
                    title: '${o['name']} • ${fmtMoney(o['grand_total'])}',
                    subtitle: '${fmtDate(o['transaction_date'])} • ${str(o['status'])}',
                    color: const Color(0xFF229BF4),
                  ),
                  if (o != recent.last) const SizedBox(height: 14),
                ],
              ],
            ),
    );
  }

  Widget _buildFooter() {
    return const Center(
      child: Text(
        'Live from the ERP. Pull down to refresh.',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: AppTheme.mutedGray,
          fontSize: 11,
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE6EAF0)),
    );
  }

  String _initials(String value) {
    final parts = value.trim().split(RegExp(r'\s+'));

    if (parts.isEmpty || parts.first.isEmpty) {
      return 'WE';
    }

    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }

    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 15,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE6EAF0)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 23),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 21,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.mutedGray,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppTheme.primaryBlue, size: 21),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  color: AppTheme.black,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  const _ActivityRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 21),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.mutedGray,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
