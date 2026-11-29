import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';

class AddonsManagementScreen extends StatefulWidget {
  const AddonsManagementScreen({super.key});

  @override
  State<AddonsManagementScreen> createState() => _AddonsManagementScreenState();
}

class _AddonsManagementScreenState extends State<AddonsManagementScreen> {
  String _visibilityFilter = 'all'; // 'all', 'visible', 'invisible'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<OwnerProvider>(context, listen: false).loadCatalogue();
    });
  }

  void _showAddEditDialog(BuildContext context, OwnerProvider owner, {Map<String, dynamic>? item}) {
    final l10n = AppLocalizations.of(context);
    final isEdit = item != null;
    final nameCtrl = TextEditingController(text: isEdit ? (item['name_en'] ?? '') : '');
    final priceCtrl = TextEditingController(text: isEdit ? '${item['price'] ?? ''}' : '');
    final piecesCtrl = TextEditingController(text: isEdit ? '${item['pieces'] ?? 1}' : '1');
    final descCtrl = TextEditingController(text: isEdit ? (item['description_en'] ?? '') : '');
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEdit ? l10n.translate('edit_addon') : l10n.translate('add_addon')),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Extra Papad'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: priceCtrl,
                decoration: const InputDecoration(labelText: 'Price (₹)', hintText: 'e.g. 10'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Price is required';
                  if (double.tryParse(v.trim()) == null) return 'Enter a valid price';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: piecesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Pieces (Quantity per serving)',
                  hintText: 'e.g. 4 for 4 Rotlis, or 1 for Papad',
                  prefixIcon: Icon(Icons.pin_outlined),
                ),
                keyboardType: TextInputType.number,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Pieces is required';
                  final n = int.tryParse(v.trim());
                  if (n == null || n <= 0) return 'Enter a valid number of pieces (at least 1)';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Description (optional)'),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(ctx);
              try {
                final pieces = int.tryParse(piecesCtrl.text.trim()) ?? 1;
                if (isEdit) {
                  await owner.updateFoodItem(
                    item['id'],
                    name: nameCtrl.text.trim(),
                    price: double.parse(priceCtrl.text.trim()),
                    pieces: pieces,
                    description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
                  );
                } else {
                  await owner.createFoodItem(
                    name: nameCtrl.text.trim(),
                    price: double.parse(priceCtrl.text.trim()),
                    pieces: pieces,
                    description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
                  );
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(isEdit ? 'Add-on updated!' : 'Add-on created!')),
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
      ),
    );
  }

  void _confirmDelete(BuildContext context, OwnerProvider owner, dynamic item) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.translate('delete_addon')),
        content: Text(l10n.translate('delete_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.translate('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await owner.deleteFoodItem(item['id']);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Add-on deleted successfully.')),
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
            child: Text(l10n.translate('confirm'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final owner = Provider.of<OwnerProvider>(context);
    final allItems = owner.catalogue;

    final filteredItems = allItems.where((item) {
      final isVisible = item['is_visible'] == true;
      if (_visibilityFilter == 'visible') return isVisible;
      if (_visibilityFilter == 'invisible') return !isVisible;
      return true;
    }).toList();

    final visibleCount = allItems.where((i) => i['is_visible'] == true).length;
    final invisibleCount = allItems.where((i) => i['is_visible'] != true).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('extra_addons_management')),
        backgroundColor: AppTheme.primaryOrange,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryOrange,
        onPressed: () => _showAddEditDialog(context, owner),
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(l10n.translate('add_addon'), style: const TextStyle(color: Colors.white)),
      ),
      body: Column(
        children: [
          // Visibility Filter Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: Colors.grey.shade50,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    key: const Key('filter_chip_all'),
                    label: Text('${l10n.translate('all_addons')} (${allItems.length})'),
                    selected: _visibilityFilter == 'all',
                    onSelected: (val) {
                      if (val) setState(() => _visibilityFilter = 'all');
                    },
                    selectedColor: AppTheme.primaryOrange.withValues(alpha: 0.15),
                    labelStyle: TextStyle(
                      color: _visibilityFilter == 'all' ? AppTheme.primaryOrange : Colors.black87,
                      fontWeight: _visibilityFilter == 'all' ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('filter_chip_visible'),
                    avatar: Icon(
                      Icons.visibility,
                      size: 16,
                      color: _visibilityFilter == 'visible' ? Colors.green.shade800 : Colors.green.shade600,
                    ),
                    label: Text('${l10n.translate('visible_addons')} ($visibleCount)'),
                    selected: _visibilityFilter == 'visible',
                    onSelected: (val) {
                      if (val) setState(() => _visibilityFilter = 'visible');
                    },
                    selectedColor: Colors.green.shade50,
                    labelStyle: TextStyle(
                      color: _visibilityFilter == 'visible' ? Colors.green.shade800 : Colors.black87,
                      fontWeight: _visibilityFilter == 'visible' ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('filter_chip_invisible'),
                    avatar: Icon(
                      Icons.visibility_off,
                      size: 16,
                      color: _visibilityFilter == 'invisible' ? Colors.grey.shade800 : Colors.grey.shade600,
                    ),
                    label: Text('${l10n.translate('invisible_addons')} ($invisibleCount)'),
                    selected: _visibilityFilter == 'invisible',
                    onSelected: (val) {
                      if (val) setState(() => _visibilityFilter = 'invisible');
                    },
                    selectedColor: Colors.grey.shade200,
                    labelStyle: TextStyle(
                      color: _visibilityFilter == 'invisible' ? Colors.black87 : Colors.grey.shade700,
                      fontWeight: _visibilityFilter == 'invisible' ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),

          Expanded(
            child: RefreshIndicator(
              onRefresh: () => owner.loadCatalogue(),
              child: owner.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filteredItems.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _visibilityFilter == 'all'
                                    ? Icons.food_bank_outlined
                                    : _visibilityFilter == 'visible'
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                size: 60,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _visibilityFilter == 'all'
                                    ? 'No add-ons yet. Tap + to add one.'
                                    : l10n.translate('no_addons_match_filter'),
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 15),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                          itemCount: filteredItems.length,
                          itemBuilder: (ctx, i) {
                            final item = filteredItems[i] as Map<String, dynamic>;
                            final isVisible = item['is_visible'] == true;
                            final isActive = item['is_active'] == true;

                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: Row(
                                  children: [
                                    // Visibility indicator
                                    Icon(
                                      isVisible ? Icons.visibility : Icons.visibility_off,
                                      color: isVisible ? Colors.green.shade600 : Colors.grey.shade400,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  item['name_en'] ?? '',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 14,
                                                    color: isActive ? Colors.black87 : Colors.grey,
                                                    decoration: isActive ? null : TextDecoration.lineThrough,
                                                  ),
                                                ),
                                              ),
                                              if (!isActive)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.red.shade100,
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: const Text('DELETED', style: TextStyle(fontSize: 9, color: Colors.red, fontWeight: FontWeight.bold)),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Builder(
                                            builder: (_) {
                                              final pieces = (item['pieces'] is int)
                                                  ? item['pieces'] as int
                                                  : (int.tryParse('${item['pieces']}') ?? 1);
                                              final pieceText = pieces > 1 ? 'for $pieces pcs' : 'for 1 pc';
                                              return Text(
                                                '₹${item['price'] ?? 0} $pieceText${item['description_en'] != null && (item['description_en'] as String).isNotEmpty ? ' • ${item['description_en']}' : ''}',
                                                style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: isVisible ? Colors.green.shade50 : Colors.grey.shade100,
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(
                                                color: isVisible ? Colors.green.shade200 : Colors.grey.shade300,
                                              ),
                                            ),
                                            child: Text(
                                              isVisible ? l10n.translate('visible') : l10n.translate('invisible'),
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: isVisible ? Colors.green.shade800 : Colors.grey.shade600,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Actions
                                    if (isActive) ...[
                                      // Visibility toggle
                                      IconButton(
                                        tooltip: isVisible ? l10n.translate('invisible') : l10n.translate('visible'),
                                        icon: Icon(
                                          isVisible ? Icons.visibility_off : Icons.visibility,
                                          size: 20,
                                          color: isVisible ? Colors.orange.shade700 : Colors.green.shade600,
                                        ),
                                        onPressed: () async {
                                          try {
                                            await owner.toggleAddonVisibility(item['id'], !isVisible);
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
                                      ),
                                      // Edit
                                      IconButton(
                                        tooltip: l10n.translate('edit_addon'),
                                        icon: const Icon(Icons.edit, size: 20, color: Colors.blue),
                                        onPressed: () => _showAddEditDialog(context, owner, item: item),
                                      ),
                                      // Delete
                                      IconButton(
                                        tooltip: l10n.translate('delete_addon'),
                                        icon: Icon(Icons.delete_outline, size: 20, color: Colors.red.shade600),
                                        onPressed: () => _confirmDelete(context, owner, item),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }
}
