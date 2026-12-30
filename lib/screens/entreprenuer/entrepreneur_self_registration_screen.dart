import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../services/api/api_exception.dart';
import '../../services/registration_api.dart';

class EntrepreneurSelfRegistrationScreen extends StatefulWidget {
  const EntrepreneurSelfRegistrationScreen({super.key});

  @override
  State<EntrepreneurSelfRegistrationScreen> createState() =>
      _EntrepreneurSelfRegistrationScreenState();
}

class _EntrepreneurSelfRegistrationScreenState
    extends State<EntrepreneurSelfRegistrationScreen> {
  final _basicFormKey = GlobalKey<FormState>();
  final _accountFormKey = GlobalKey<FormState>();

  final _firstName = TextEditingController();
  final _middleName = TextEditingController();
  final _lastName = TextEditingController();
  final _referralId = TextEditingController();
  final _email = TextEditingController();
  final _mobile = TextEditingController();
  final _alternateMobile = TextEditingController();
  final _userId = TextEditingController();
  final _reportsTo = TextEditingController();
  final _supplierName = TextEditingController();
  final _customerName = TextEditingController();
  final _address1 = TextEditingController();
  final _address2 = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _pincode = TextEditingController();
  final _businessName = TextEditingController();
  final _businessTypeOther = TextEditingController();
  final _industry = TextEditingController();
  final _yearEstablished = TextEditingController();
  final _website = TextEditingController();
  final _pan = TextEditingController();
  final _gstin = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();

  final List<_RegistrationService> _services = [];

  int _step = 0;
  String? _gender;
  String? _businessType;
  DateTime? _dateOfBirth;
  bool _leadGenerator = false;
  bool _serviceProvider = false;
  bool _supplierCustomer = false;
  bool _showPassword = false;
  bool _showConfirmPassword = false;
  bool _acceptedTerms = false;
  bool _submitting = false;

  static const _stepTitles = [
    'Basic details',
    'Choose your role',
    'Contact details',
    'Business details',
    'Identity details',
    'Create login',
  ];

  @override
  void dispose() {
    for (final controller in [
      _firstName,
      _middleName,
      _lastName,
      _referralId,
      _email,
      _mobile,
      _alternateMobile,
      _userId,
      _reportsTo,
      _supplierName,
      _customerName,
      _address1,
      _address2,
      _city,
      _state,
      _pincode,
      _businessName,
      _businessTypeOther,
      _industry,
      _yearEstablished,
      _website,
      _pan,
      _gstin,
      _password,
      _confirmPassword,
    ]) {
      controller.dispose();
    }
    for (final service in _services) {
      service.dispose();
    }
    super.dispose();
  }

  Future<void> _selectDateOfBirth() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(today.year - 25, today.month, today.day),
      firstDate: DateTime(1900),
      lastDate: today,
      helpText: 'Select your date of birth',
    );
    if (picked != null) {
      setState(() => _dateOfBirth = picked);
    }
  }

  void _next() {
    if (_step == 0) {
      if (!(_basicFormKey.currentState?.validate() ?? false)) return;
      if (_dateOfBirth == null) {
        _message('Please select your date of birth.');
        return;
      }
    }

    if (_step == 1 &&
        !_leadGenerator &&
        !_serviceProvider &&
        !_supplierCustomer) {
      _message('Please select at least one entrepreneur role.');
      return;
    }

    if (_step == 5) {
      _submitRegistration();
      return;
    }

    setState(() => _step++);
  }

  void _skip() {
    if (_step == 0 || _step == 1 || _step == 5) return;
    setState(() => _step++);
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _step--);
  }

  Future<void> _submitRegistration() async {
    if (_submitting) return;
    if (!(_accountFormKey.currentState?.validate() ?? false)) return;
    if (!_acceptedTerms) {
      _message('Please accept the terms to continue.');
      return;
    }
    // The server requires these, but the contact step can be skipped.
    if (_mobile.text.trim().isEmpty || _city.text.trim().isEmpty) {
      setState(() => _step = 2);
      _message('Please enter your mobile number and city to register.');
      return;
    }

    setState(() => _submitting = true);
    String serverMessage;
    try {
      serverMessage = await RegistrationApi.instance.register(_registrationData());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _message(e.errors.isNotEmpty ? e.errors.values.join('\n') : e.message);
      return;
    }
    if (!mounted) return;
    setState(() => _submitting = false);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Registration submitted'),
        content: Text(
          '${serverMessage.isNotEmpty ? '$serverMessage\n\n' : ''}'
          'An administrator must approve your account before you can sign in '
          'with ${_email.text.trim()}.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Navigator.of(context).pop();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// Payload for `entrepreneur_registration.register`. Empty optional fields
  /// are left out.
  Map<String, dynamic> _registrationData() {
    String? text(TextEditingController c) {
      final value = c.text.trim();
      return value.isEmpty ? null : value;
    }

    final dob = _dateOfBirth!;
    final data = <String, dynamic>{
      'first_name': text(_firstName),
      'middle_name': text(_middleName),
      'last_name': text(_lastName),
      'gender': _gender,
      'date_of_birth': '${dob.year.toString().padLeft(4, '0')}-'
          '${dob.month.toString().padLeft(2, '0')}-'
          '${dob.day.toString().padLeft(2, '0')}',
      'referral_id': text(_referralId),
      'entrepreneur_types': [
        if (_leadGenerator) 'lead_generator',
        if (_serviceProvider) 'service_provider',
        if (_supplierCustomer) 'supplier_customer',
      ],
      'user_id': _leadGenerator ? text(_userId) : null,
      'reports_to': _leadGenerator ? text(_reportsTo) : null,
      'supplier_name': _supplierCustomer ? text(_supplierName) : null,
      'customer_name': _supplierCustomer ? text(_customerName) : null,
      'email': text(_email),
      'mobile_no': text(_mobile),
      'alternate_mobile_no': text(_alternateMobile),
      'address_line1': text(_address1),
      'address_line2': text(_address2),
      'city': text(_city),
      'state': text(_state),
      'pincode': text(_pincode),
      'business_name': text(_businessName),
      'business_type':
          _businessType == 'Other' ? text(_businessTypeOther) : _businessType,
      'industry': text(_industry),
      'year_of_establishment': text(_yearEstablished),
      'website': text(_website),
      'pan': text(_pan)?.toUpperCase(),
      'gstin': text(_gstin)?.toUpperCase(),
      'password': _password.text,
      'accept_terms': 1,
      if (_serviceProvider && _services.isNotEmpty)
        'services': [
          for (final s in _services)
            {
              'service': text(s.service),
              'service_name': text(s.name),
              'agreed_rate': double.tryParse(s.rate.text.trim()),
              'description': text(s.description),
            }..removeWhere((_, v) => v == null),
        ],
    };
    data.removeWhere((_, v) => v == null);
    return data;
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _addService() {
    setState(() => _services.add(_RegistrationService()));
  }

  void _removeService(int index) {
    setState(() {
      _services[index].dispose();
      _services.removeAt(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        backgroundColor: AppTheme.cream,
        foregroundColor: AppTheme.darkBlue,
        elevation: 0,
        title: const Text(
          'Entrepreneur Registration',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _progressHeader(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                children: [
                  Text(
                    _stepTitles[_step],
                      style: const TextStyle(
                        color: AppTheme.darkBlue,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _stepSubtitle(),
                      style: const TextStyle(
                        color: AppTheme.mutedGray,
                        fontSize: 13,
                      ),
                    ),
                  const SizedBox(height: 20),
                  _buildStepContent(),
                ],
              ),
            ),
            _bottomActions(),
          ],
        ),
      ),
    );
  }

  Widget _progressHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'STEP ${_step + 1} OF 6',
                style: const TextStyle(
                  color: AppTheme.darkBlue,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
              const Spacer(),
              Text(
                '${((_step + 1) / 6 * 100).round()}% completed',
                style: const TextStyle(
                  color: AppTheme.mutedGray,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: (_step + 1) / 6,
              minHeight: 6,
              backgroundColor: const Color(0xFFE2E8EF),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppTheme.primaryBlue),
            ),
          ),
        ],
      ),
    );
  }

  String _stepSubtitle() {
    switch (_step) {
      case 0:
        return 'Tell us a little about yourself. Referral ID is optional.';
      case 1:
        return 'Choose all the roles that describe your work.';
      case 2:
        return 'Add your contact information now or complete it later.';
      case 3:
        return 'Share your business information. You can skip this step.';
      case 4:
        return 'Tax and identity details can be added to your profile later.';
      case 5:
        return 'Create the email and password you will use to sign in.';
      default:
        return '';
    }
  }

  Widget _buildStepContent() {
    switch (_step) {
      case 0:
        return _basicDetailsStep();
      case 1:
        return _rolesStep();
      case 2:
        return _contactStep();
      case 3:
        return _businessStep();
      case 4:
        return _identityStep();
      case 5:
        return _accountStep();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _basicDetailsStep() {
    return Form(
      key: _basicFormKey,
      child: _panel(
        children: [
          _field('First Name', _firstName, required: true),
          _field('Middle Name', _middleName),
          _field('Last Name', _lastName),
          _dropdown(
            'Gender',
            _gender,
            const ['Female', 'Male', 'Other', 'Prefer not to say'],
            (value) => setState(() => _gender = value),
          ),
          _dateField(),
          _field(
            'Referral ID (Optional)',
            _referralId,
            hint: 'Enter referral ID if you have one',
          ),
          const _InfoNote(
            'No referral ID? No problem. You can continue without it.',
          ),
        ],
      ),
    );
  }

  Widget _rolesStep() {
    return _panel(
      children: [
        _roleOption(
          title: 'Lead Generator / Sales',
          description:
              'Collects leads personally and can manage team members who report to them.',
          value: _leadGenerator,
          onChanged: (value) => setState(() => _leadGenerator = value),
        ),
        if (_leadGenerator) ...[
          const SizedBox(height: 12),
          _field('User ID', _userId, hint: 'Optional for now'),
          _field('Reports To', _reportsTo, hint: 'Optional'),
        ],
        const Divider(height: 28),
        _roleOption(
          title: 'Service Provider',
          description:
              'Provides services such as teaching, consulting or system administration.',
          value: _serviceProvider,
          onChanged: (value) => setState(() => _serviceProvider = value),
        ),
        if (_serviceProvider) ...[
          const SizedBox(height: 12),
          const Text(
            'Services offered',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.darkBlue,
            ),
          ),
          const SizedBox(height: 8),
          if (_services.isEmpty)
            const _InfoNote('You can add services now or later in your profile.'),
          ...List.generate(_services.length, _serviceCard),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _addService,
              icon: const Icon(Icons.add),
              label: const Text('Add service'),
            ),
          ),
        ],
        const Divider(height: 28),
        _roleOption(
          title: 'Supplier & Customer',
          description:
              'Supplies products to RR Enterprises and also purchases from us.',
          value: _supplierCustomer,
          onChanged: (value) => setState(() => _supplierCustomer = value),
        ),
        if (_supplierCustomer) ...[
          const SizedBox(height: 12),
          _field('Supplier Name (Optional)', _supplierName),
          _field('Customer Name (Optional)', _customerName),
          const _InfoNote(
            'Supplier and Customer records can be created later if left blank.',
          ),
        ],
      ],
    );
  }

  Widget _contactStep() {
    return _panel(
      children: [
        _field(
          'Email Address',
          _email,
          keyboardType: TextInputType.emailAddress,
          hint: 'Email for contact (optional at this step)',
        ),
        _field(
          'Mobile Number',
          _mobile,
          required: true,
          keyboardType: TextInputType.phone,
          prefixText: '+91  ',
        ),
        _field(
          'Alternate Mobile Number',
          _alternateMobile,
          keyboardType: TextInputType.phone,
          prefixText: '+91  ',
        ),
        _field('Address Line 1', _address1),
        _field('Address Line 2', _address2),
        _field('City', _city, required: true),
        _field('State', _state),
        _field(
          'Pincode',
          _pincode,
          keyboardType: TextInputType.number,
        ),
        const _InfoNote(
          'You can skip this step and add your contact details from My Profile after creating your account.',
        ),
      ],
    );
  }

  Widget _businessStep() {
    return _panel(
      children: [
        _field('Business Name', _businessName),
        _dropdown(
          'Business Type',
          _businessType,
          const [
            'Sole Proprietorship',
            'Partnership',
            'Private Limited',
            'Self Help Group',
            'Other',
          ],
          (value) => setState(() => _businessType = value),
        ),
        if (_businessType == 'Other')
          _field('If Other, specify business type', _businessTypeOther),
        _field('Industry', _industry),
        _field(
          'Year of Establishment',
          _yearEstablished,
          keyboardType: TextInputType.number,
        ),
        _field(
          'Website',
          _website,
          keyboardType: TextInputType.url,
        ),
        const _InfoNote(
          'Business details are optional during registration and can be completed later.',
        ),
      ],
    );
  }

  Widget _identityStep() {
    return _panel(
      children: [
        _field(
          'PAN Number',
          _pan,
          textCapitalization: TextCapitalization.characters,
          hint: 'Enter PAN number (optional)',
        ),
        _field(
          'GSTIN',
          _gstin,
          textCapitalization: TextCapitalization.characters,
          hint: 'Enter GSTIN (optional)',
        ),
        const _InfoNote(
          'You can add or update identity and tax details later from your profile.',
        ),
      ],
    );
  }

  Widget _accountStep() {
    return Form(
      key: _accountFormKey,
      child: _panel(
        children: [
          _field(
            'Email Address',
            _email,
            required: true,
            keyboardType: TextInputType.emailAddress,
            hint: 'This will be your login email',
          ),
          _passwordField(
            'Create Password',
            _password,
            visible: _showPassword,
            onToggle: () => setState(() => _showPassword = !_showPassword),
          ),
          _passwordField(
            'Confirm Password',
            _confirmPassword,
            visible: _showConfirmPassword,
            onToggle: () => setState(
              () => _showConfirmPassword = !_showConfirmPassword,
            ),
            confirm: true,
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _acceptedTerms,
            activeColor: AppTheme.primaryBlue,
            onChanged: (value) =>
                setState(() => _acceptedTerms = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'I agree to the Terms & Conditions and Privacy Policy.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          const _InfoNote(
            'Your account will be registered as an Entrepreneur. Admin and Logistics access cannot be selected here.',
          ),
        ],
      ),
    );
  }

  Widget _panel({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EAF0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1) const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }

  Widget _roleOption({
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return CheckboxListTile(
      value: value,
      onChanged: (checked) => onChanged(checked ?? false),
      activeColor: AppTheme.primaryBlue,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        title,
        style: const TextStyle(
          color: AppTheme.black,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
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
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Service ${index + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                onPressed: () => _removeService(index),
                icon: const Icon(Icons.delete_outline, color: Colors.red),
              ),
            ],
          ),
          _field('Service', service.service, required: true),
          _field('Service Name', service.name),
          _field(
            'Agreed Rate',
            service.rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          _field('Description', service.description, maxLines: 2),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    bool required = false,
    String? hint,
    String? prefixText,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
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
          decoration: _decoration(
            hint: hint ?? 'Enter ${label.toLowerCase()}',
            prefixText: prefixText,
          ),
        ),
      ],
    );
  }

  Widget _passwordField(
    String label,
    TextEditingController controller, {
    required bool visible,
    required VoidCallback onToggle,
    bool confirm = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label, required: true),
        TextFormField(
          controller: controller,
          obscureText: !visible,
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter $label';
            }
            if (!confirm && value.length < 8) {
              return 'Password must contain at least 8 characters';
            }
            if (confirm && value != _password.text) {
              return 'Passwords do not match';
            }
            return null;
          },
          decoration: _decoration(
            hint: label,
            suffix: IconButton(
              onPressed: onToggle,
              icon: Icon(
                visible ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dropdown(
    String label,
    String? value,
    List<String> options,
    ValueChanged<String?> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label),
        DropdownButtonFormField<String>(
          value: value,
          isExpanded: true,
          items: options
              .map(
                (item) => DropdownMenuItem(
                  value: item,
                  child: Text(item),
                ),
              )
              .toList(),
          onChanged: onChanged,
          decoration: _decoration(hint: 'Select $label'),
        ),
      ],
    );
  }

  Widget _dateField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldLabel('Date of Birth', required: true),
        InkWell(
          onTap: _selectDateOfBirth,
          child: InputDecorator(
            decoration: _decoration(
              hint: 'Select date of birth',
              suffix: const Icon(Icons.calendar_month_outlined),
            ),
            child: Text(
              _dateOfBirth == null
                  ? 'Select date of birth'
                  : '${_dateOfBirth!.day.toString().padLeft(2, '0')}/'
                      '${_dateOfBirth!.month.toString().padLeft(2, '0')}/'
                      '${_dateOfBirth!.year}',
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

  InputDecoration _decoration({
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
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 13,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE7EBF0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: AppTheme.primaryBlue,
          width: 1.4,
        ),
      ),
    );
  }

  Widget _bottomActions() {
    final canSkip = _step >= 2 && _step <= 4;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
      decoration: BoxDecoration(
        color: AppTheme.white,
        border: Border(
          top: BorderSide(color: Colors.grey.withValues(alpha: 0.18)),
        ),
      ),
      child: Row(
        children: [
          if (_step > 0)
            OutlinedButton(
              onPressed: _back,
              child: const Text('Back'),
            )
          else
            TextButton(
              onPressed: _back,
              child: const Text('Cancel'),
            ),
          const Spacer(),
          if (canSkip)
            TextButton(
              onPressed: _skip,
              child: const Text('Skip'),
            ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _submitting ? null : _next,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryBlue,
              foregroundColor: Colors.white,
              minimumSize: const Size(112, 46),
            ),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(_step == 5 ? 'Create Account' : 'Next'),
          ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String label;
  final bool required;

  const _FieldLabel(this.label, {this.required = false});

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
            TextSpan(text: label),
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

class _InfoNote extends StatelessWidget {
  final String text;

  const _InfoNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF4FF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: AppTheme.darkBlue,
          fontSize: 12,
          height: 1.4,
        ),
      ),
    );
  }
}

class _RegistrationService {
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
