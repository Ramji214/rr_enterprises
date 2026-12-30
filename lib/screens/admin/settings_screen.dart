
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../services/api/rr_api.dart';
import '../../services/auth_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _pushNotifications = true;
  bool _orderAlerts = true;
  bool _inventoryAlerts = true;
  bool _deliveryAlerts = true;
  bool _biometricLogin = false;
  String _language = 'English';

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// Edits the default Company record in the ERP.
  Future<void> _editCompanyDetails() async {
    final company = await runWithProgress(context, () async {
      final name = await RrApi.defaultCompany();
      return RrApi.docs.getDocument(Doctypes.company, name);
    });
    if (company == null || !mounted) return;
    final nameController = TextEditingController(
      text: str(company['company_name']),
    );
    final emailController = TextEditingController(
      text: str(company['email']),
    );
    final phoneController = TextEditingController(text: str(company['phone']));

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Company Details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Company name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Company email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Contact number',
                  hintText: 'Enter contact number',
                  border: OutlineInputBorder(),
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
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    final data = {
      'company_name': nameController.text.trim(),
      'email': emailController.text.trim(),
      'phone': phoneController.text.trim(),
      'modified': company['modified'],
    };
    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();

    if (result == true && mounted) {
      await runWithProgress(
        context,
        () => RrApi.docs.updateDocument(
            Doctypes.company, company['name'].toString(), data),
        success: 'Company details saved.',
      );
    }
  }

  Future<void> _changePassword() async {
    final currentController = TextEditingController();
    final newController = TextEditingController();
    final confirmController = TextEditingController();
    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Change Password'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: currentController,
                  obscureText: obscureCurrent,
                  decoration: InputDecoration(
                    labelText: 'Current password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureCurrent
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setDialogState(() {
                          obscureCurrent = !obscureCurrent;
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: newController,
                  obscureText: obscureNew,
                  decoration: InputDecoration(
                    labelText: 'New password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureNew
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setDialogState(() {
                          obscureNew = !obscureNew;
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmController,
                  obscureText: obscureConfirm,
                  decoration: InputDecoration(
                    labelText: 'Confirm new password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureConfirm
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setDialogState(() {
                          obscureConfirm = !obscureConfirm;
                        });
                      },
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
            ElevatedButton(
              onPressed: () {
                if (currentController.text.isEmpty ||
                    newController.text.isEmpty ||
                    confirmController.text.isEmpty) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('Please complete all password fields.'),
                    ),
                  );
                  return;
                }

                if (newController.text.length < 8) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'New password must be at least 8 characters.',
                      ),
                    ),
                  );
                  return;
                }

                if (newController.text != confirmController.text) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('New passwords do not match.'),
                    ),
                  );
                  return;
                }

                Navigator.pop(dialogContext, true);
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );

    final oldPassword = currentController.text;
    final newPassword = newController.text;
    currentController.dispose();
    newController.dispose();
    confirmController.dispose();

    if (result == true && mounted) {
      await runWithProgress(
        context,
        () => ApiClient.instance.post(
          'frappe.core.doctype.user.user.update_password',
          body: {'new_password': newPassword, 'old_password': oldPassword},
        ),
        success: 'Password changed.',
      );
    }
  }

  Future<void> _confirmLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'Do you want to return to the login screen?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );

    if (shouldLogout == true) {
      await AuthService.instance.logout();
      if (mounted) context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.cream,
      appBar: AppBar(
        backgroundColor: AppTheme.white,
        foregroundColor: AppTheme.black,
        elevation: 0,
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          _buildProfileHeader(),
          const SizedBox(height: 22),

          _sectionTitle('Company'),
          _buildSettingsCard(
            children: [
              _settingsTile(
                icon: Icons.business_outlined,
                title: 'Company Profile',
                subtitle: 'RR Enterprises contact details',
                onTap: _editCompanyDetails,
              ),
            ],
          ),

          const SizedBox(height: 20),
          _sectionTitle('Account'),
          _buildSettingsCard(
            children: [
              _settingsTile(
                icon: Icons.person_outline,
                title: 'Admin Profile',
                subtitle: 'View your administrator profile',
                onTap: () => context.go('/admin/profile'),
              ),
              _buildDivider(),
              _settingsTile(
                icon: Icons.lock_outline,
                title: 'Change Password',
                subtitle: 'Update your account password',
                onTap: _changePassword,
              ),
            ],
          ),

          const SizedBox(height: 20),
          _sectionTitle('Notifications'),
          _buildSettingsCard(
            children: [
              _switchTile(
                icon: Icons.notifications_active_outlined,
                title: 'Push Notifications',
                subtitle: 'Enable or disable all app alerts',
                value: _pushNotifications,
                onChanged: (value) {
                  setState(() {
                    _pushNotifications = value;
                    if (!value) {
                      _orderAlerts = false;
                      _inventoryAlerts = false;
                      _deliveryAlerts = false;
                    }
                  });
                },
              ),
              _buildDivider(),
              _switchTile(
                icon: Icons.shopping_bag_outlined,
                title: 'Order Alerts',
                subtitle: 'New orders and order status',
                value: _orderAlerts,
                onChanged: _pushNotifications
                    ? (value) => setState(() => _orderAlerts = value)
                    : null,
              ),
              _buildDivider(),
              _switchTile(
                icon: Icons.inventory_2_outlined,
                title: 'Inventory Alerts',
                subtitle: 'Low stock and replenishment',
                value: _inventoryAlerts,
                onChanged: _pushNotifications
                    ? (value) => setState(() => _inventoryAlerts = value)
                    : null,
              ),
              _buildDivider(),
              _switchTile(
                icon: Icons.local_shipping_outlined,
                title: 'Delivery Alerts',
                subtitle: 'Dispatch and delivery updates',
                value: _deliveryAlerts,
                onChanged: _pushNotifications
                    ? (value) => setState(() => _deliveryAlerts = value)
                    : null,
              ),
              _buildDivider(),
              _settingsTile(
                icon: Icons.notifications_none_outlined,
                title: 'View Notifications',
                subtitle: 'See recent activity and alerts',
                onTap: () => context.go('/admin/notifications'),
              ),
            ],
          ),

          const SizedBox(height: 20),
          _sectionTitle('Preferences'),
          _buildSettingsCard(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    _iconBox(Icons.language_outlined, AppTheme.primaryBlue),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Language',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.black,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Choose your app language',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedGray,
                            ),
                          ),
                        ],
                      ),
                    ),
                    DropdownButton<String>(
                      value: _language,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(
                          value: 'English',
                          child: Text('English'),
                        ),
                        DropdownMenuItem(
                          value: 'Tamil',
                          child: Text('Tamil'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _language = value);
                        _showMessage(
                          'Language preference updated for this session.',
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),
          _sectionTitle('Security'),
          _buildSettingsCard(
            children: [
              _switchTile(
                icon: Icons.fingerprint,
                title: 'Biometric Login',
                subtitle: 'Use fingerprint or device authentication',
                value: _biometricLogin,
                onChanged: (value) {
                  setState(() => _biometricLogin = value);
                  _showMessage(
                    'Demo preference updated. Device authentication '
                    'is not connected yet.',
                  );
                },
              ),
              _buildDivider(),
              _settingsTile(
                icon: Icons.verified_user_outlined,
                title: 'Privacy & Security',
                subtitle: 'Account security information',
                onTap: () => _showMessage(
                  'Security controls will be available after backend setup.',
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),
          _sectionTitle('About'),
          _buildSettingsCard(
            children: [
              _settingsTile(
                icon: Icons.info_outline,
                title: 'About RR Enterprises',
                subtitle: 'App information and version',
                trailing: const Text(
                  'v1.0.0',
                  style: TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 12,
                  ),
                ),
                onTap: () {
                  showAboutDialog(
                    context: context,
                    applicationName: 'RR Enterprises',
                    applicationVersion: '1.0.0',
                    applicationIcon: const Icon(
                      Icons.business,
                      color: AppTheme.primaryBlue,
                      size: 36,
                    ),
                    children: const [
                      Text(
                        'Entrepreneur, inventory, order and logistics '
                        'management platform.',
                      ),
                    ],
                  );
                },
              ),
              _buildDivider(),
              _settingsTile(
                icon: Icons.support_agent_outlined,
                title: 'Help & Support',
                subtitle: 'Get help with the application',
                onTap: () => _showMessage(
                  'Support contact details will be configured later.',
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: _confirmLogout,
            icon: const Icon(Icons.logout, color: Colors.red),
            label: const Text(
              'Log Out',
              style: TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
              side: BorderSide(
                color: Colors.red.withValues(alpha: 0.35),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text(
              'RR Enterprises • Version 1.0.0',
              style: TextStyle(
                color: AppTheme.mutedGray,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppTheme.white,
        selectedIndex: 0,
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
              context.go('/admin/logistics');
              break;
            case 4:
              context.go('/admin/inventory');
              break;
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Women',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping),
            label: 'Logistics',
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

  Widget _buildProfileHeader() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.grey.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  AppTheme.primaryBlue,
                  AppTheme.darkBlue,
                ],
              ),
              borderRadius: BorderRadius.circular(17),
            ),
            child: const Icon(
              Icons.business,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RR Enterprises',
                  style: TextStyle(
                    color: AppTheme.black,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Administrator Settings',
                  style: TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 12,
                  ),
                ),
                SizedBox(height: 7),
                Row(
                  children: [
                    Icon(
                      Icons.circle,
                      color: Colors.green,
                      size: 9,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'Admin account',
                      style: TextStyle(
                        color: Colors.green,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 10),
      child: Text(
        title,
        style: const TextStyle(
          color: AppTheme.black,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildSettingsCard({required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: Colors.grey.withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: const EdgeInsets.only(left: 72),
      child: Divider(
        height: 1,
        thickness: 1,
        color: Colors.grey.withValues(alpha: 0.12),
      ),
    );
  }

  Widget _iconBox(IconData icon, Color color) {
    return Container(
      height: 42,
      width: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 5,
      ),
      leading: _iconBox(icon, AppTheme.primaryBlue),
      title: Text(
        title,
        style: const TextStyle(
          color: AppTheme.black,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          subtitle,
          style: const TextStyle(
            color: AppTheme.mutedGray,
            fontSize: 11,
          ),
        ),
      ),
      trailing: trailing ??
          const Icon(
            Icons.chevron_right,
            color: AppTheme.mutedGray,
          ),
      onTap: onTap,
    );
  }

  Widget _switchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 4,
      ),
      secondary: _iconBox(icon, AppTheme.primaryBlue),
      title: Text(
        title,
        style: const TextStyle(
          color: AppTheme.black,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          subtitle,
          style: const TextStyle(
            color: AppTheme.mutedGray,
            fontSize: 11,
          ),
        ),
      ),
      value: value,
      activeTrackColor: AppTheme.primaryBlue,
      onChanged: onChanged,
    );
  }
}
