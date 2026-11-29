import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/services/upi_notification_parser_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/owner_provider.dart';
import '../auth/login_screen.dart';
import 'addons_management_screen.dart';
import 'daily_menu_screen.dart';
import 'orders_screen.dart';
import 'reports_screen.dart';
import 'thali_templates_screen.dart';

class OwnerHomeScreen extends StatefulWidget {
  const OwnerHomeScreen({super.key});

  @override
  State<OwnerHomeScreen> createState() => _OwnerHomeScreenState();
}

class _OwnerHomeScreenState extends State<OwnerHomeScreen> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      owner.loadInitialData();
      UpiNotificationParserService.instance.initialize(owner);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);
    final owner = Provider.of<OwnerProvider>(context);

    final pages = [
      const OwnerOrdersScreen(),
      const DailyMenuScreen(),
      const OwnerReportsScreen(),
      _buildProfileTab(context, l10n, auth, owner),
    ];

    return Scaffold(
      body: pages[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book),
            label: 'Menu',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart),
            label: 'Reports',
          ),
          NavigationDestination(
            icon: Icon(Icons.store),
            label: 'Kitchen',
          ),
        ],
      ),
    );
  }

  Widget _buildProfileTab(BuildContext context, AppLocalizations l10n, AuthProvider auth, OwnerProvider owner) {
    final rest = owner.restaurant ?? auth.restaurant ?? {};
    final approvalStatus = rest['approval_status'] ?? 'pending';
    final isApproved = approvalStatus == 'approved';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kitchen & Account'),
        actions: [
          PopupMenuButton<String>(
            tooltip: l10n.translate('switch_language'),
            icon: const Icon(Icons.language, color: AppTheme.primaryOrange),
            onSelected: (lang) => auth.setLanguage(lang),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'en', child: Text('English')),
              PopupMenuItem(value: 'hi', child: Text('हिन्दी')),
              PopupMenuItem(value: 'gu', child: Text('ગુજરાતી')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: AppTheme.primaryOrange.withValues(alpha: 0.15),
                        backgroundImage: auth.user?['avatar_url'] != null
                            ? NetworkImage(ApiConstants.formatImageUrl(auth.user!['avatar_url']))
                            : null,
                        child: auth.user?['avatar_url'] == null
                            ? const Icon(Icons.storefront, size: 32, color: AppTheme.primaryOrange)
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rest['name'] ?? 'My Tiffin Kitchen',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'Owner: ${auth.user?['name'] ?? ''}',
                              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isApproved ? Colors.green.shade50 : Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isApproved ? Colors.green.shade300 : Colors.amber.shade300,
                          ),
                        ),
                        child: Text(
                          'Status: ${approvalStatus.toUpperCase()}',
                          style: TextStyle(
                            color: isApproved ? Colors.green.shade900 : Colors.amber.shade900,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (rest['upi_id'] != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'UPI: ${rest['upi_id']}',
                            style: TextStyle(
                              color: Colors.blue.shade900,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.phone, color: AppTheme.primaryOrange),
            title: const Text('Contact & Cancellation Phone'),
            subtitle: Text(rest['contact_phone'] ?? 'Not set'),
          ),
          ListTile(
            leading: const Icon(Icons.location_on, color: AppTheme.primaryOrange),
            title: const Text('Kitchen Address'),
            subtitle: Text(rest['address'] ?? 'Not set'),
          ),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade300),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        const Icon(Icons.qr_code_scanner, color: AppTheme.primaryOrange),
                        const SizedBox(width: 8),
                        const Text(
                          'UPI Payment Verification',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    title: const Text(
                      'Auto-verify via Phone Notifications',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      owner.isAutoUpiVerificationEnabled
                          ? 'Active: incoming bank/UPI notifications on this phone will auto-verify pending customer orders.'
                          : 'Disabled: manual approval required with "Verify UPI" button.',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    value: owner.isAutoUpiVerificationEnabled,
                    activeColor: AppTheme.primaryOrange,
                    onChanged: (val) async {
                      try {
                        await owner.setAutoUpiVerification(val);
                        if (val) {
                          final granted = await UpiNotificationParserService.instance.isNotificationAccessGranted();
                          if (!granted && context.mounted) {
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Notification Access Needed'),
                                content: const Text(
                                  'To automatically detect incoming UPI payments from Google Pay, PhonePe, Paytm, or bank SMS, please allow SnapOrder in Android Notification Access settings.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Later'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      UpiNotificationParserService.instance.openNotificationSettings();
                                    },
                                    child: const Text('Open Settings'),
                                  ),
                                ],
                              ),
                            );
                          }
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                val
                                    ? 'Auto UPI verification enabled'
                                    : 'Auto UPI verification disabled (Manual approval mode)',
                              ),
                              backgroundColor: Colors.green.shade700,
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(e.toString().replaceAll('Exception: ', '')),
                              backgroundColor: Colors.red.shade700,
                            ),
                          );
                        }
                      }
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.bug_report_outlined, size: 18),
                      label: const Text('Test Notification Parser / Simulator', style: TextStyle(fontSize: 13)),
                      onPressed: () => _showNotificationSimulatorDialog(context, owner),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.dashboard_customize, color: AppTheme.primaryOrange),
            title: Text(l10n.translate('thali_templates')),
            subtitle: const Text('Manage reusable thali configurations & pricing'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ThaliTemplatesScreen()),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.food_bank, color: AppTheme.primaryOrange),
            title: Text(l10n.translate('extra_addons_management')),
            subtitle: const Text('Add, edit, delete & show/hide extra add-ons'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddonsManagementScreen()),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.exit_to_app, color: Colors.red),
            title: Text(l10n.translate('logout'), style: const TextStyle(color: Colors.red)),
            onTap: () async {
              await auth.logout();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
          ),
        ],
      ),
    );
  }

  void _showNotificationSimulatorDialog(BuildContext context, OwnerProvider owner) {
    final controller = TextEditingController(
      text: 'Received ₹120.00 from Customer Rahul. UPI Ref 432198765432',
    );
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.mark_email_read_outlined, color: AppTheme.primaryOrange),
                SizedBox(width: 8),
                Text('Test Notification Event', style: TextStyle(fontSize: 16)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Simulate an incoming UPI/Bank notification to test parser and auto-order matching:',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Notification Text',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('Quick Samples:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        label: const Text('Google Pay', style: TextStyle(fontSize: 11)),
                        onPressed: () {
                          controller.text = 'Received ₹150.00 from Amit Patel. UPI Ref: 432109876543';
                        },
                      ),
                      ActionChip(
                        label: const Text('PhonePe', style: TextStyle(fontSize: 11)),
                        onPressed: () {
                          controller.text = 'Payment of ₹120 received from Priya Shah. Txn ID: 498765432109';
                        },
                      ),
                      ActionChip(
                        label: const Text('Bank SMS', style: TextStyle(fontSize: 11)),
                        onPressed: () {
                          controller.text = 'A/c *1234 credited by INR 200.00 on 29-Nov by UPI/412389123456/Karan';
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final text = controller.text.trim();
                  if (text.isEmpty) return;

                  final res = await UpiNotificationParserService.instance.handleIncomingNotificationText(text);
                  if (context.mounted) {
                    final isSuccess = res['success'] == true;
                    final isMatched = res['matched'] == true;
                    final msg = res['message'] ?? (isMatched ? 'Payment auto-verified!' : 'Processed');
                    showDialog(
                      context: context,
                      builder: (infoCtx) => AlertDialog(
                        title: Row(
                          children: [
                            Icon(
                              isMatched ? Icons.check_circle : (isSuccess ? Icons.info : Icons.error),
                              color: isMatched ? Colors.green : (isSuccess ? Colors.blue : Colors.red),
                            ),
                            const SizedBox(width: 8),
                            Text(isMatched ? 'Order Auto-Verified!' : 'Result'),
                          ],
                        ),
                        content: Text(msg),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(infoCtx),
                            child: const Text('OK'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                child: const Text('Process'),
              ),
            ],
          );
        },
      ),
    );
  }
}
