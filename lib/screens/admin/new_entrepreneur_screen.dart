import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/services/api/rr_api.dart';

class NewEntrepreneurScreen extends StatefulWidget {
  const NewEntrepreneurScreen({super.key});

  @override
  State<NewEntrepreneurScreen> createState() => _NewEntrepreneurScreenState();
}

class _NewEntrepreneurScreenState extends State<NewEntrepreneurScreen> {
  final _formKey = GlobalKey<FormState>();

  final _firstName = TextEditingController();
  final _middleName = TextEditingController();
  final _lastName = TextEditingController();
  final _email = TextEditingController();
  final _userId = TextEditingController();
  final _supplier = TextEditingController();
  final _customer = TextEditingController();
  final _mobile = TextEditingController();
  final _alternateMobile = TextEditingController();
  final _reportsTo = TextEditingController();
  final _address1 = TextEditingController();
  final _address2 = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _pincode = TextEditingController();
  final _businessName = TextEditingController();
  final _yearEstablished = TextEditingController();
  final _website = TextEditingController();
  final _industry = TextEditingController();
  final _pan = TextEditingController();
  final _gstin = TextEditingController();
  final _notes = TextEditingController();

  String? _gender;
  String? _salutation;
  String? _maritalStatus;
  String _status = 'Active';
  final String _country = 'India';
  bool _saving = false;
  String? _businessType;
  DateTime? _dateOfBirth;

  bool _leadGenerator = false;
  bool _serviceProvider = false;
  bool _supplierCustomer = false;

  final List<_ServiceEntry> _services = [];

  @override
  void dispose() {
    for (final controller in [
      _firstName,
      _middleName,
      _lastName,
      _email,
      _userId,
      _supplier,
      _customer,
      _mobile,
      _alternateMobile,
      _reportsTo,
      _address1,
      _address2,
      _city,
      _state,
      _pincode,
      _businessName,
      _yearEstablished,
      _website,
      _industry,
      _pan,
      _gstin,
      _notes,
    ]) {
      controller.dispose();
    }
    for (final service in _services) {
      service.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Select date of birth',
    );
    if (selected != null) {
      setState(() => _dateOfBirth = selected);
    }
  }

  void _addService() {
    setState(() => _services.add(_ServiceEntry()));
  }

  void _removeService(int index) {
    setState(() {
      _services[index].dispose();
      _services.removeAt(index);
    });
  }

  /// Creates the Entrepreneur record. [asDraft] saves it as Inactive.
  Future<void> _save({bool asDraft = false}) async {
    if (!_formKey.currentState!.validate()) return;
    if (_dateOfBirth == null) {
      showMessage(context, 'Please select the date of birth.');
      return;
    }
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();

    final data = <String, dynamic>{
      'naming_series': 'ENT-.YYYY.-.#####',
      'salutation': ?_salutation,
      'first_name': _firstName.text.trim(),
      'middle_name': ?text(_middleName),
      'last_name': ?text(_lastName),
      'gender': ?_gender,
      'date_of_birth': apiDate(_dateOfBirth!),
      'marital_status': ?_maritalStatus,
      'status': asDraft ? 'Inactive' : _status,
      'reports_to': ?text(_reportsTo),
      'is_lead_generator': _leadGenerator ? 1 : 0,
      'is_service_provider': _serviceProvider ? 1 : 0,
      'is_supplier_customer': _supplierCustomer ? 1 : 0,
      'supplier': ?text(_supplier),
      'customer': ?text(_customer),
      'email': _email.text.trim(),
      'mobile_no': _mobile.text.trim(),
      'alternate_mobile_no': ?text(_alternateMobile),
      'user': ?text(_userId),
      'address_line_1': ?text(_address1),
      'address_line_2': ?text(_address2),
      'city': ?text(_city),
      'state': ?text(_state),
      'pincode': ?text(_pincode),
      'country': _country,
      'business_name': ?text(_businessName),
      'business_type': ?_businessType,
      'industry': ?text(_industry),
      if (text(_yearEstablished) != null)
        'year_of_establishment': int.tryParse(_yearEstablished.text.trim()),
      'website': ?text(_website),
      'pan_number': ?text(_pan),
      'gstin': ?text(_gstin),
      'notes': ?text(_notes),
      if (_services.isNotEmpty)
        'services': [
          for (final s in _services)
            {
              'service': s.service.text.trim(),
              if (s.rate.text.trim().isNotEmpty) 'rate': toNum(s.rate.text),
              if (s.description.text.trim().isNotEmpty)
                'description': s.description.text.trim(),
            },
        ],
    };

    setState(() => _saving = true);
    try {
      final saved = await RrApi.docs.createDocument(Doctypes.entrepreneur, data);
      RrApi.clearEntrepreneurCache();
      if (!mounted) return;
      showMessage(context, 'Entrepreneur ${saved['name'] ?? ''} saved');
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/admin/entrepreneurs');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.darkBlue,
        elevation: 0,
        title: const Text(
          'New Entrepreneur',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            _introCard(),
            const SizedBox(height: 14),
            _section(
              title: 'Personal Details',
              subtitle: 'Enter the entrepreneur’s basic information.',
              child: Column(
                children: [
                  _readOnlyField('Series', 'ENT-.YYYY.-.#####'),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'Gender',
                    value: _gender,
                    items: const ['Female', 'Male', 'Other'],
                    onChanged: (value) => setState(() => _gender = value),
                  ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'Salutation',
                    value: _salutation,
                    items: const ['Ms', 'Mrs', 'Mr', 'Dr'],
                    onChanged: (value) => setState(() => _salutation = value),
                  ),
                  const SizedBox(height: 12),
                  _dateField(),
                  const SizedBox(height: 12),
                  _textField(
                    'First Name',
                    _firstName,
                    required: true,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 12),
                  _textField(
                    'Middle Name',
                    _middleName,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 12),
                  _textField(
                    'Last Name',
                    _lastName,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'Marital Status',
                    value: _maritalStatus,
                    items: const [
                      'Single',
                      'Married',
                      'Widowed',
                      'Divorced',
                    ],
                    onChanged: (value) =>
                        setState(() => _maritalStatus = value),
                  ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'Status',
                    value: _status,
                    items: const ['Active', 'Inactive'],
                    onChanged: (value) =>
                        setState(() => _status = value ?? 'Active'),
                  ),
                  const SizedBox(height: 12),
                  _textField('Reports To', _reportsTo),
                  const SizedBox(height: 6),
                  const _Hint(
                    'The entrepreneur this person works under. Their login users follow the same hierarchy.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _section(
              title: 'Entrepreneur Roles',
              subtitle:
                  'Select one or more roles. Related fields appear below.',
              child: Column(
                children: [
                  _roleTile(
                    title: 'Lead Generator / Sales',
                    description: 'Collects leads personally and manages team members who collect leads and report to them.',
                    value: _leadGenerator,
                    onChanged: (value) =>
                        setState(() => _leadGenerator = value),
                  ),
                  const Divider(height: 18),
                  _roleTile(
                    title: 'Service Provider',
                    description: 'Provides services such as teaching, consulting or system administration.',
                    value: _serviceProvider,
                    onChanged: (value) =>
                        setState(() => _serviceProvider = value),
                  ),
                  const Divider(height: 18),
                  _roleTile(
                    title: 'Supplier & Customer',
                    description: 'Supplies to us and also buys from us.',
                    value: _supplierCustomer,
                    onChanged: (value) =>
                        setState(() => _supplierCustomer = value),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _section(
              title: 'Contact Details',
              child: Column(
                children: [
                  _textField(
                    'Email',
                    _email,
                    required: true,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 12),
                  _textField(
                    'Mobile No',
                    _mobile,
                    required: true,
                    keyboardType: TextInputType.phone,
                    prefixText: '+91 ',
                  ),
                  const SizedBox(height: 12),
                  _textField(
                    'Alternate Mobile No',
                    _alternateMobile,
                    keyboardType: TextInputType.phone,
                    prefixText: '+91 ',
                  ),
                  const SizedBox(height: 12),
                  _textField('User ID', _userId, required: _leadGenerator),
                  const SizedBox(height: 6),
                  const _Hint(
                    'Login user. Required for a Lead Generator when team members report to this user.',
                  ),
                ],
              ),
            ),
            if (_serviceProvider) ...[
              const SizedBox(height: 14),
              _section(
                title: 'Services Offered',
                subtitle: 'Add the services provided by this entrepreneur.',
                child: Column(
                  children: [
                    if (_services.isEmpty)
                      const _EmptyInline('No services added yet.'),
                    ...List.generate(
                      _services.length,
                      (index) => _serviceCard(index),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _addService,
                        icon: const Icon(Icons.add),
                        label: const Text('Add Service'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_supplierCustomer) ...[
              const SizedBox(height: 14),
              _section(
                title: 'Supplier / Customer',
                child: Column(
                  children: [
                    _textField('Supplier', _supplier),
                    const SizedBox(height: 6),
                    const _Hint('Created automatically on save if left empty.'),
                    const SizedBox(height: 12),
                    _textField('Customer', _customer),
                    const SizedBox(height: 6),
                    const _Hint('Created automatically on save if left empty.'),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            _section(
              title: 'Address',
              child: Column(
                children: [
                  _textField('Address Line 1', _address1),
                  const SizedBox(height: 12),
                  _textField('Address Line 2', _address2),
                  const SizedBox(height: 12),
                  _textField('City', _city),
                  const SizedBox(height: 12),
                  _textField('State', _state),
                  const SizedBox(height: 12),
                  _textField(
                    'Pincode',
                    _pincode,
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 12),
                  _readOnlyField('Country', _country),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _section(
              title: 'Business Details',
              child: Column(
                children: [
                  _textField('Business Name', _businessName),
                  const SizedBox(height: 12),
                  _textField(
                    'Year of Establishment',
                    _yearEstablished,
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'Business Type',
                    value: _businessType,
                    items: const [
                      'Sole Proprietorship',
                      'Partnership',
                      'Private Limited',
                      'Self Help Group',
                      'Other',
                    ],
                    onChanged: (value) => setState(() => _businessType = value),
                  ),
                  const SizedBox(height: 12),
                  _textField('Website', _website),
                  const SizedBox(height: 12),
                  _textField('Industry', _industry),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _section(
              title: 'Identity & Tax Details',
              child: Column(
                children: [
                  _textField(
                    'PAN Number',
                    _pan,
                    textCapitalization: TextCapitalization.characters,
                  ),
                  const SizedBox(height: 12),
                  _textField(
                    'GSTIN',
                    _gstin,
                    textCapitalization: TextCapitalization.characters,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _section(
              title: 'Notes',
              child: _textField(
                'Notes',
                _notes,
                maxLines: 4,
                hint: 'Add any additional information...',
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => _save(asDraft: true),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      foregroundColor: AppTheme.darkBlue,
                    ),
                    child: const Text('Save Draft'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : () => _save(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryBlue,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Save Entrepreneur'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Saves an Entrepreneur record in the ERP. Save Draft stores it as Inactive.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.mutedGray, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _introCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE6EAF0)),
      ),
      child: const Row(
        children: [
          CircleAvatar(
            backgroundColor: Color(0xFFEAF4FF),
            child: Icon(Icons.person_add_alt_1, color: AppTheme.darkBlue),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Register Entrepreneur',
                  style: TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Complete the relevant details and choose the roles.',
                  style: TextStyle(color: AppTheme.mutedGray, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _section({
    required String title,
    String? subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE6EAF0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.darkBlue,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(color: AppTheme.mutedGray, fontSize: 12),
            ),
          ],
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _roleTile({
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: value,
      activeColor: AppTheme.primaryBlue,
      onChanged: (checked) => onChanged(checked ?? false),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          description,
          style: const TextStyle(
            color: AppTheme.mutedGray,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  Widget _serviceCard(int index) {
    final service = _services[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6EAF0)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Service ${index + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => _removeService(index),
                tooltip: 'Remove service',
                icon: const Icon(Icons.delete_outline, color: Colors.red),
              ),
            ],
          ),
          _textField('Service', service.service, required: true),
          const SizedBox(height: 10),
          _textField('Service Name', service.name),
          const SizedBox(height: 10),
          _textField(
            'Agreed Rate',
            service.rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 10),
          _textField('Description', service.description, maxLines: 2),
        ],
      ),
    );
  }

  Widget _dateField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldLabel('Date of Birth', required: true),
        InkWell(
          onTap: _pickDateOfBirth,
          borderRadius: BorderRadius.circular(11),
          child: InputDecorator(
            decoration: _inputDecoration(
              hint: 'Select date of birth',
              suffix: const Icon(Icons.calendar_month_outlined),
            ),
            child: Text(
              _dateOfBirth == null
                  ? 'Select date of birth'
                  : '${_dateOfBirth!.day.toString().padLeft(2, '0')}/${_dateOfBirth!.month.toString().padLeft(2, '0')}/${_dateOfBirth!.year}',
              style: TextStyle(
                color: _dateOfBirth == null
                    ? AppTheme.mutedGray
                    : AppTheme.black,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _textField(
    String label,
    TextEditingController controller, {
    bool required = false,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    String? prefixText,
    String? hint,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label, required: required),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          maxLines: maxLines,
          validator: required
              ? (value) => value == null || value.trim().isEmpty
                    ? 'Please enter $label'
                    : null
              : null,
          decoration: _inputDecoration(
            hint: hint ?? 'Enter ${label.toLowerCase()}',
            prefixText: prefixText,
          ),
        ),
      ],
    );
  }

  Widget _dropdown({
    required String label,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label),
        DropdownButtonFormField<String>(
          value: value,
          isExpanded: true,
          items: items
              .map(
                (item) => DropdownMenuItem(
                  value: item,
                  child: Text(item, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: onChanged,
          decoration: _inputDecoration(hint: 'Select $label'),
        ),
      ],
    );
  }

  Widget _readOnlyField(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label),
        InputDecorator(
          decoration: _inputDecoration(),
          child: Text(value, style: const TextStyle(color: AppTheme.black)),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({
    String? hint,
    String? prefixText,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixText: prefixText,
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFFF4F5F7),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: Color(0xFFE8EBF0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AppTheme.primaryBlue, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  final bool required;

  const _FieldLabel(this.text, {this.required = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            color: AppTheme.black,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          children: [
            TextSpan(text: text),
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: Colors.red),
              ),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  final String text;

  const _Hint(this.text);

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: const TextStyle(
          color: AppTheme.mutedGray,
          fontSize: 11,
          height: 1.4,
        ),
      ),
    );
  }
}

class _EmptyInline extends StatelessWidget {
  final String text;

  const _EmptyInline(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(color: AppTheme.mutedGray, fontSize: 12),
      ),
    );
  }
}

class _ServiceEntry {
  final service = TextEditingController();
  final name = TextEditingController();
  final rate = TextEditingController();
  final description = TextEditingController();

  void dispose() {
    service.dispose();
    name.dispose();
    rate.dispose();
    description.dispose();
  }
}
