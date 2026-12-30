import 'package:flutter/material.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';
import 'package:rr_enterprises/services/entrepreneur_service.dart';

class EntrepreneurProfileScreen extends StatefulWidget {
  const EntrepreneurProfileScreen({super.key});

  @override
  State<EntrepreneurProfileScreen> createState() =>
      _EntrepreneurProfileScreenState();
}

class _EntrepreneurProfileScreenState extends State<EntrepreneurProfileScreen> {
  Map<String, dynamic> _doc = const {};
  bool _loading = true;
  Object? _error;

  String _v(String field, [String fallback = 'Not added']) => str(_doc[field], fallback);

  String get _address {
    final parts = ['address_line_1', 'address_line_2', 'city', 'state', 'pincode']
        .map((f) => str(_doc[f]))
        .where((x) => x.isNotEmpty);
    return parts.isEmpty ? 'Not added' : parts.join(', ');
  }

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
      final doc = await EntrepreneurService.current(refresh: true);
      if (mounted) setState(() => _doc = doc);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Edits contact, address and business fields on her Entrepreneur record.
  Future<void> _edit() async {
    if (_doc.isEmpty) return;
    const fields = {
      'mobile_no': 'Mobile number',
      'alternate_mobile_no': 'Alternate mobile',
      'address_line_1': 'Address line 1',
      'address_line_2': 'Address line 2',
      'city': 'City',
      'state': 'State',
      'pincode': 'Pincode',
      'business_name': 'Business name',
      'industry': 'Industry',
      'website': 'Website',
    };
    final controllers = {
      for (final f in fields.keys) f: TextEditingController(text: str(_doc[f])),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit Profile'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in fields.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: controllers[e.key],
                    decoration: InputDecoration(
                      labelText: e.value,
                      border: const OutlineInputBorder(),
                    ),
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
    final data = <String, dynamic>{
      for (final e in controllers.entries) e.key: e.value.text.trim(),
      'modified': _doc['modified'],
    };
    for (final c in controllers.values) {
      c.dispose();
    }
    if (ok != true || !mounted) return;
    final saved = await runWithProgress(
      context,
      () => RrApi.docs.updateDocument(Doctypes.entrepreneur, _doc['name'].toString(), data),
      success: 'Profile saved.',
    );
    if (saved != null) {
      RrApi.clearEntrepreneurCache();
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = [
      if (toInt(_doc['is_lead_generator']) == 1) 'Lead Generator / Sales',
      if (toInt(_doc['is_service_provider']) == 1) 'Service Provider',
      if (toInt(_doc['is_supplier_customer']) == 1) 'Supplier & Customer',
    ];
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: AppTheme.darkBlue,
        foregroundColor: AppTheme.white,
        elevation: 0,
        title: const Text(
          'My Profile',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading || _error != null)
              ApiStateView(
                loading: _loading,
                error: _error,
                onRetry: _load,
                compact: true,
                child: const SizedBox.shrink(),
              ),
            _profileHeader(),
            const SizedBox(height: 18),
            _sectionCard(
              title: 'Personal Details',
              icon: Icons.person_outline_rounded,
              rows: [
                _ProfileRow(label: 'Full Name', value: _v('full_name')),
                _ProfileRow(label: 'Email Address', value: _v('email')),
                _ProfileRow(label: 'Mobile Number', value: _v('mobile_no')),
                _ProfileRow(label: 'Entrepreneur ID', value: _v('name')),
                _ProfileRow(label: 'Date of Birth', value: fmtDate(_doc['date_of_birth'], 'Not added')),
              ],
            ),
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Business Details',
              icon: Icons.storefront_outlined,
              rows: [
                _ProfileRow(label: 'Business Name', value: _v('business_name')),
                _ProfileRow(label: 'Business Type', value: _v('business_type')),
                _ProfileRow(label: 'Business Address', value: _address),
                _ProfileRow(label: 'GSTIN', value: _v('gstin')),
              ],
            ),
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Entrepreneur Roles',
              icon: Icons.work_outline_rounded,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: roles.isEmpty
                    ? const [_RoleChip(label: 'No roles set')]
                    : [for (final r in roles) _RoleChip(label: r)],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('EDIT PROFILE'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.darkBlue,
                  side: const BorderSide(color: AppTheme.primaryBlue),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppTheme.gold.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.gold.withValues(alpha: 0.45),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Color(0xFF946200),
                    size: 19,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Your details from the RR Enterprises ERP. Contact RR to change '
                      'your name, email or roles.',
                      style: TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _profileHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE2E7EF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            height: 76,
            width: 76,
            decoration: BoxDecoration(
              color: AppTheme.primaryBlue.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_rounded,
              color: AppTheme.primaryBlue,
              size: 42,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _v('full_name', 'Entrepreneur'),
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${_v('name', '')} • ${_v('registration_status', '')}',
            style: const TextStyle(color: AppTheme.mutedGray, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF5EF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${_v('status', 'Active')} Account',
              style: const TextStyle(
                color: Color(0xFF23865A),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    List<_ProfileRow>? rows,
    Widget? child,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E7EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppTheme.primaryBlue, size: 20),
              const SizedBox(width: 9),
              Text(
                title,
                style: const TextStyle(
                  color: AppTheme.darkBlue,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (rows != null)
            ...rows.map((row) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: row,
                )),
          if (child != null) child,
        ],
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppTheme.mutedGray,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: AppTheme.darkBlue,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.primaryBlue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: AppTheme.primaryBlue.withValues(alpha: 0.18),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppTheme.darkBlue,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
