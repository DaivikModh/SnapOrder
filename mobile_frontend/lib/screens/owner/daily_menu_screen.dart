import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';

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
      Provider.of<OwnerProvider>(context, listen: false).loadMenus();
    });
  }

  void _createDraftDialog(BuildContext context, OwnerProvider owner) {
    int? selectedTemplateId;
    if (owner.templates.isNotEmpty) {
      selectedTemplateId = owner.templates.first['id'];
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Daily Menu Draft'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Date: $_todayDate', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              const Text('Select starting template:'),
              const SizedBox(height: 8),
              if (owner.templates.isEmpty)
                const Text('No templates found. Please add a Thali template first.')
              else
                DropdownButtonFormField<int>(
                  value: selectedTemplateId,
                  items: owner.templates.map<DropdownMenuItem<int>>((t) {
                    return DropdownMenuItem<int>(
                      value: t['id'] is int ? t['id'] as int : int.tryParse('${t['id']}') ?? 0,
                      child: Text('${t['name_en']} (₹${t['standard_price']})'),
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
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await owner.createDailyMenuDraft(
                  menuDate: _todayDate,
                  templateId: selectedTemplateId,
                );
              },
              child: const Text('Create Draft'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final owner = Provider.of<OwnerProvider>(context);

    // Look for today's menu in owner.menus
    dynamic todayMenu;
    for (var m in owner.menus) {
      if (m['menu_date'] != null && m['menu_date'].toString().startsWith(_todayDate)) {
        todayMenu = m;
        break;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily Menu Manager'),
      ),
      body: RefreshIndicator(
        onRefresh: owner.loadMenus,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Today's Status Banner
            Card(
              color: todayMenu != null && todayMenu['status'] == 'published'
                  ? Colors.green.shade50
                  : Colors.amber.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Today's Menu: $_todayDate",
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: todayMenu != null && todayMenu['status'] == 'published'
                                ? Colors.green.shade700
                                : Colors.amber.shade800,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            todayMenu != null ? todayMenu['status'].toString().toUpperCase() : 'NOT CREATED',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      todayMenu != null && todayMenu['status'] == 'published'
                          ? 'This menu is currently live and customers can place orders.'
                          : 'Draft menu is not visible to customers until explicitly published.',
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                    ),
                    const SizedBox(height: 14),
                    if (todayMenu == null)
                      ElevatedButton.icon(
                        onPressed: () => _createDraftDialog(context, owner),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.translate('create_draft')),
                      )
                    else if (todayMenu['status'] == 'draft')
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen),
                        onPressed: () => owner.publishDailyMenu(todayMenu['id']),
                        icon: const Icon(Icons.publish),
                        label: Text(l10n.translate('publish_menu')),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            const Text('Recent Menus History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (owner.menus.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Text('No past menus found'),
              )
            else
              ...owner.menus.map((m) {
                final dateStr = m['menu_date'] != null ? m['menu_date'].toString().split('T')[0] : '';
                final isPublished = m['status'] == 'published';

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(
                      isPublished ? Icons.check_circle : Icons.edit_note,
                      color: isPublished ? Colors.green : Colors.orange,
                    ),
                    title: Text('Menu for $dateStr', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Status: ${m['status']} • Items: ${m['item_count'] ?? 1}'),
                    trailing: isPublished
                        ? const Text('Published', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold))
                        : OutlinedButton(
                            onPressed: () => owner.publishDailyMenu(m['id']),
                            child: const Text('Publish'),
                          ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
