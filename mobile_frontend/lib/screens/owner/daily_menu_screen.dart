import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';
import 'thali_templates_screen.dart';
import 'menu_history_screen.dart';
import 'addons_management_screen.dart';
import '../../widgets/loading_dialog.dart';

class DailyMenuScreen extends StatefulWidget {
  const DailyMenuScreen({super.key});

  @override
  State<DailyMenuScreen> createState() => _DailyMenuScreenState();
}

class _DailyMenuScreenState extends State<DailyMenuScreen> {
  final String _todayDate = DateTime.now().toIso8601String().split('T')[0];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      owner.loadMenus();
      owner.loadTemplates();
    });
  }

  void _createDraftDialog(BuildContext context, OwnerProvider owner) {
    int? selectedTemplateId;
    if (owner.templates.isNotEmpty) {
      final firstId = owner.templates.first['id'];
      selectedTemplateId = firstId is int ? firstId : int.tryParse('$firstId');
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Daily Menu Draft'),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 400,
              minWidth: MediaQuery.of(ctx).size.width * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Date: $_todayDate', style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Flexible(
                      child: Text(
                        'Select starting template:',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(50, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ThaliTemplatesScreen()),
                        ).then((_) {
                          owner.loadTemplates();
                          owner.loadMenus();
                        });
                      },
                      child: const Text('Manage', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (owner.templates.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: const Text(
                      'No custom templates configured yet. A standard Daily Thali (Roti, Sabzi, Dal, Rice) will be generated automatically.',
                      style: TextStyle(fontSize: 12, color: Colors.black87),
                    ),
                  )
                else
                  DropdownButtonFormField<int>(
                    initialValue: selectedTemplateId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                    items: owner.templates.map<DropdownMenuItem<int>>((t) {
                      final tid = t['id'] is int ? t['id'] as int : int.tryParse('${t['id']}') ?? 0;
                      return DropdownMenuItem<int>(
                        value: tid,
                        child: Text(
                          '${t['name_en']} (₹${t['standard_price']})',
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      setDialogState(() {
                        selectedTemplateId = val;
                      });
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await owner.createDailyMenuDraft(
                    menuDate: _todayDate,
                    templateId: selectedTemplateId,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Draft menu created successfully!')),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}'),
                        backgroundColor: Colors.red.shade700,
                      ),
                    );
                  }
                }
              },
              child: const Text('Create Draft'),
            ),
          ],
        ),
      ),
    );
  }

  void _showUnpublishConfirmDialog(BuildContext context, OwnerProvider owner, dynamic menuId) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.translate('unpublish_menu')),
        content: Text(l10n.translate('unpublish_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.translate('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () async {
              Navigator.pop(ctx);
              LoadingDialog.show(context, message: 'Unpublishing menu...');
              try {
                await owner.unpublishDailyMenu(menuId);
                if (context.mounted) {
                  LoadingDialog.hide(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Menu unpublished! Customers can no longer place new orders.')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  LoadingDialog.hide(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}'),
                      backgroundColor: Colors.red.shade700,
                    ),
                  );
                }
              }
            },
            child: Text(l10n.translate('confirm'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteDraft(BuildContext context, OwnerProvider owner, dynamic menuId, String menuName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Draft Menu'),
        content: Text('Are you sure you want to delete the draft "$menuName"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              LoadingDialog.show(context, message: 'Deleting draft menu...');
              try {
                await owner.deleteDailyMenuDraft(menuId);
                if (context.mounted) {
                  LoadingDialog.hide(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Draft menu deleted successfully')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  LoadingDialog.hide(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}'),
                      backgroundColor: Colors.red.shade700,
                    ),
                  );
                }
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _showEditMenuDialog(BuildContext context, OwnerProvider owner, dynamic menu) async {
    final l10n = AppLocalizations.of(context);

    // Show loading dialog while fetching detailed menu
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    final fullMenu = await owner.getDailyMenuById(menu['id']);
    if (context.mounted) {
      Navigator.pop(context); // close loading indicator
    }

    if (fullMenu == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to load menu details'), backgroundColor: Colors.red),
        );
      }
      return;
    }

    final items = (fullMenu['items'] as List<dynamic>? ?? []);
    final primaryItem = items.isNotEmpty ? items.first : null;

    final nameCtrl = TextEditingController(
      text: primaryItem?['name_en_snapshot'] ?? 'Daily Thali',
    );
    final priceCtrl = TextEditingController(
      text: primaryItem != null ? '${primaryItem['price']}' : '120',
    );

    int? selectedTemplateId = primaryItem != null && primaryItem['thali_template_id'] != null
        ? (primaryItem['thali_template_id'] is int
            ? primaryItem['thali_template_id']
            : int.tryParse('${primaryItem['thali_template_id']}'))
        : null;

    final List<Map<String, dynamic>> components = [];
    if (primaryItem != null && primaryItem['components'] != null) {
      for (var c in primaryItem['components']) {
        components.add({
          'component_name': c['component_name_snapshot'] ?? c['food_name'] ?? '',
          'quantity': (c['quantity'] != null) ? '${c['quantity']}' : '1',
          'is_required': c['is_required'] != false,
          'is_modifiable': c['is_modifiable'] != false,
        });
      }
    }

    if (components.isEmpty) {
      components.addAll([
        {'component_name': 'Phulka Roti (4 pcs)', 'quantity': '4', 'is_required': true, 'is_modifiable': true},
        {'component_name': 'Dry Sabzi', 'quantity': '1', 'is_required': true, 'is_modifiable': true},
        {'component_name': 'Gravy Sabzi', 'quantity': '1', 'is_required': true, 'is_modifiable': true},
        {'component_name': 'Dal / Kadhi', 'quantity': '1', 'is_required': true, 'is_modifiable': false},
        {'component_name': 'Steamed Rice', 'quantity': '1', 'is_required': true, 'is_modifiable': true},
      ]);
    }

    final formKey = GlobalKey<FormState>();

    if (!context.mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l10n.translate('edit_menu')),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: fullMenu['status'] == 'published' ? Colors.green.shade100 : Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    (fullMenu['status'] ?? '').toString().toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: fullMenu['status'] == 'published' ? Colors.green.shade800 : Colors.amber.shade900,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: MediaQuery.of(ctx).size.width * 0.9,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (owner.templates.isNotEmpty) ...[
                        const Text('Base Thali Template:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        DropdownButtonFormField<int?>(
                          initialValue: selectedTemplateId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          ),
                          hint: const Text('Custom / Manual Configuration', overflow: TextOverflow.ellipsis, maxLines: 1),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Custom (No Template)', overflow: TextOverflow.ellipsis, maxLines: 1),
                            ),
                            ...owner.templates.map<DropdownMenuItem<int?>>((t) {
                              final tid = t['id'] is int ? t['id'] as int : int.tryParse('${t['id']}');
                              return DropdownMenuItem<int?>(
                                value: tid,
                                child: Text(
                                  '${t['name_en']} (₹${t['standard_price']})',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              );
                            }),
                          ],
                          onChanged: (val) {
                            setDialogState(() {
                              selectedTemplateId = val;
                              if (val != null) {
                                final chosen = owner.templates.firstWhere((t) {
                                  final tid = t['id'] is int ? t['id'] as int : int.tryParse('${t['id']}');
                                  return tid == val;
                                }, orElse: () => {});
                                if (chosen.isNotEmpty) {
                                  nameCtrl.text = chosen['name_en'] ?? nameCtrl.text;
                                  priceCtrl.text = '${chosen['standard_price'] ?? priceCtrl.text}';
                                  if (chosen['components'] != null && (chosen['components'] as List).isNotEmpty) {
                                    components.clear();
                                    for (var c in chosen['components']) {
                                      components.add({
                                        'component_name': c['component_label_en'] ?? '',
                                        'quantity': '${c['default_quantity'] ?? 1}',
                                        'is_required': c['is_required'] != false,
                                        'is_modifiable': c['is_modifiable'] != false,
                                      });
                                    }
                                  }
                                }
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Menu / Thali Name *',
                          hintText: 'e.g. Daily Executive Thali',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a menu name' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: '${l10n.translate('price')} (₹) *',
                          prefixText: '₹ ',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Please enter price';
                          final p = double.tryParse(v.trim());
                          if (p == null || p < 0) return 'Enter a valid non-negative price';
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Components & Items',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              setDialogState(() {
                                components.add({
                                  'component_name': '',
                                  'quantity': '1',
                                  'is_required': true,
                                  'is_modifiable': true,
                                });
                              });
                            },
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add Item', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...components.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final c = entry.value;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  initialValue: c['component_name'],
                                  decoration: InputDecoration(
                                    labelText: 'Item #${idx + 1}',
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  ),
                                  onChanged: (val) => c['component_name'] = val,
                                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 1,
                                child: TextFormField(
                                  initialValue: '${c['quantity']}',
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Qty',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                  ),
                                  onChanged: (val) => c['quantity'] = val,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                onPressed: components.length > 1
                                    ? () {
                                        setDialogState(() {
                                          components.removeAt(idx);
                                        });
                                      }
                                    : null,
                              ),
                            ],
                          ),
                        );
                      }),
                      if (components.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8.0),
                          child: Text(
                            'The thali is empty!',
                            style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.translate('cancel')),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
                onPressed: components.isEmpty
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        Navigator.pop(ctx);
                        try {
                          final price = double.parse(priceCtrl.text.trim());
                          final formattedComponents = components.map((c) {
                            return {
                              'component_name': (c['component_name'] as String).trim(),
                              'quantity': double.tryParse('${c['quantity']}') ?? 1.0,
                              'is_required': c['is_required'] != false,
                              'is_modifiable': c['is_modifiable'] != false,
                            };
                          }).toList();

                    await owner.updateDailyMenu(
                      menu['id'],
                      templateId: selectedTemplateId,
                      price: price,
                      nameSnapshot: nameCtrl.text.trim(),
                      components: formattedComponents,
                    );

                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Daily menu updated successfully!')),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}'),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                    }
                  }
                },
                child: Text(l10n.translate('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final owner = Provider.of<OwnerProvider>(context);

    // Look for today's menus (all of them) safely comparing YYYY-MM-DD
    final todayMenus = owner.menus.where((m) {
      if (m['menu_date'] == null) return false;
      final d = m['menu_date'].toString().split('T')[0];
      return d == _todayDate;
    }).toList();

    // The first published menu today (for backward compat display)
    dynamic todayMenu;
    for (var m in todayMenus) {
      if (m['status'] == 'published') {
        todayMenu = m;
        break;
      }
    }
    todayMenu ??= todayMenus.isNotEmpty ? todayMenus.first : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily Menu Manager'),
        actions: [
          IconButton(
            tooltip: 'Thali Templates',
            icon: const Icon(Icons.dashboard_customize),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ThaliTemplatesScreen()),
              ).then((_) {
                owner.loadTemplates();
                owner.loadMenus();
              });
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await owner.loadMenus();
          await owner.loadTemplates();
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Today's Menu heading
            Text(
              l10n.translate('today_menu_owner'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              _todayDate,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),

            // All today's menus (may be multiple)
            if (todayMenus.isEmpty)
              Card(
                color: Colors.amber.shade50,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'No thali created for today yet.',
                        style: TextStyle(fontSize: 14, color: Colors.black87),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
                        onPressed: () => _createDraftDialog(context, owner),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.translate('create_draft')),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              ...todayMenus.map((m) {
                final isPublished = m['status'] == 'published';
                return Card(
                  color: isPublished ? Colors.green.shade50 : Colors.amber.shade50,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                m['name_en_snapshot'] ?? 'Daily Thali',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isPublished ? Colors.green.shade700 : Colors.amber.shade800,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                m['status'].toString().toUpperCase(),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                        if (m['price'] != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text('₹${m['price']}', style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
                          ),
                        const SizedBox(height: 10),
                        Text(
                          isPublished
                              ? 'Live — customers can place orders.'
                              : 'Draft — not visible to customers until published.',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (isPublished) ...[
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primaryOrange,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  minimumSize: const Size(60, 32),
                                ),
                                onPressed: () => _showEditMenuDialog(context, owner, m),
                                icon: const Icon(Icons.edit, size: 14),
                                label: Text(l10n.translate('edit_menu'), style: const TextStyle(fontSize: 12)),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.red.shade700,
                                  side: BorderSide(color: Colors.red.shade300),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  minimumSize: const Size(60, 32),
                                ),
                                onPressed: () => _showUnpublishConfirmDialog(context, owner, m['id']),
                                icon: const Icon(Icons.pause_circle_outline, size: 14),
                                label: Text(l10n.translate('unpublish_menu'), style: const TextStyle(fontSize: 12)),
                              ),
                            ] else ...[
                              Builder(
                                builder: (ctx) {
                                  final compCount = int.tryParse('${m['component_count'] ?? m['item_count'] ?? 1}') ?? 0;
                                  final isEmptyThali = compCount == 0;

                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppTheme.accentGreen,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          minimumSize: const Size(60, 32),
                                        ),
                                        onPressed: isEmptyThali
                                            ? null
                                            : () async {
                                                LoadingDialog.show(context, message: 'Publishing menu...');
                                                try {
                                                  await owner.publishDailyMenu(m['id']);
                                                  if (context.mounted) {
                                                    LoadingDialog.hide(context);
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      const SnackBar(content: Text('Menu published! Customers can now order.')),
                                                    );
                                                  }
                                                } catch (e) {
                                                  if (context.mounted) {
                                                    LoadingDialog.hide(context);
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      SnackBar(
                                                        content: Text(e.toString().replaceAll("Exception: ", "")),
                                                        backgroundColor: Colors.red.shade700,
                                                      ),
                                                    );
                                                  }
                                                }
                                              },
                                        icon: const Icon(Icons.publish, size: 14),
                                        label: Text(l10n.translate('publish_menu'), style: const TextStyle(fontSize: 12)),
                                      ),
                                      if (isEmptyThali) ...[
                                        const SizedBox(width: 6),
                                        const Text(
                                          'The thali is empty!',
                                          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _showEditMenuDialog(context, owner, m),
                                icon: const Icon(Icons.edit, size: 14),
                                label: Text(l10n.translate('edit_menu'), style: const TextStyle(fontSize: 12)),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.red.shade700,
                                  side: BorderSide(color: Colors.red.shade300),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  minimumSize: const Size(60, 32),
                                ),
                                onPressed: () => _confirmDeleteDraft(
                                  context,
                                  owner,
                                  m['id'],
                                  m['name_en_snapshot'] ?? 'Daily Thali',
                                ),
                                icon: const Icon(Icons.delete_outline, size: 14),
                                label: const Text('Delete Draft', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),

              // Add Another Thali button
              OutlinedButton.icon(
                onPressed: () => _createDraftDialog(context, owner),
                icon: const Icon(Icons.add, size: 16),
                label: Text(l10n.translate('add_thali')),
              ),
            ],

            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),

            // Navigation Actions: Extra Add-ons & Thali Templates (Change 3 Feature 3)
            Text(
              'Kitchen & Menu Tools',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.primaryOrange,
                      elevation: 1,
                      side: BorderSide(color: AppTheme.primaryOrange.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AddonsManagementScreen()),
                      ).then((_) => owner.loadCatalogue());
                    },
                    icon: const Icon(Icons.food_bank, size: 20, color: AppTheme.primaryOrange),
                    label: Text(
                      l10n.translate('extra_addons_management'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.primaryOrange,
                      elevation: 1,
                      side: BorderSide(color: AppTheme.primaryOrange.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ThaliTemplatesScreen()),
                      ).then((_) {
                        owner.loadTemplates();
                        owner.loadMenus();
                      });
                    },
                    icon: const Icon(Icons.dashboard_customize, size: 20, color: AppTheme.primaryOrange),
                    label: Text(
                      l10n.translate('thali_templates'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Menu History Button
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primaryOrange,
                side: const BorderSide(color: AppTheme.primaryOrange),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MenuHistoryScreen()),
                );
              },
              icon: const Icon(Icons.history, size: 18),
              label: Text(l10n.translate('menu_history')),
            ),

            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
