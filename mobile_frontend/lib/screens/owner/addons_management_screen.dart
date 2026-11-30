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
  dynamic _selectedCategoryId; // null = 'All', or integer category id

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      owner.loadCatalogue();
      owner.loadAddonCategories();
    });
  }

  void _showAddCategoryDialog(BuildContext context, OwnerProvider owner, {Map<String, dynamic>? category}) {
    final isEdit = category != null;
    final nameCtrl = TextEditingController(text: isEdit ? category['name'] : '');
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEdit ? 'Rename Category' : 'New Add-on Category'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: nameCtrl,
            decoration: const InputDecoration(labelText: 'Category Name', hintText: 'e.g. Beverages, Sweets, Extras'),
            validator: (v) => v == null || v.trim().isEmpty ? 'Category name is required' : null,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(ctx);
              try {
                if (isEdit) {
                  await owner.updateAddonCategory(category['id'], name: nameCtrl.text.trim());
                } else {
                  await owner.createAddonCategory(nameCtrl.text.trim());
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(isEdit ? 'Category updated' : 'Category created')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showDeleteCategoryDialog(BuildContext context, OwnerProvider owner, Map<String, dynamic> category) {
    final otherCategories = owner.addonCategories.where((c) => c['id'] != category['id']).toList();
    dynamic selectedMoveTo;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Delete "${category['name']}"?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('What would you like to do with the add-on items in this category?'),
              const SizedBox(height: 12),
              if (otherCategories.isNotEmpty) ...[
                DropdownButtonFormField<dynamic>(
                  value: selectedMoveTo,
                  decoration: const InputDecoration(labelText: 'Move items to another category'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Leave unassigned')),
                    ...otherCategories.map((c) => DropdownMenuItem(value: c['id'], child: Text(c['name']))),
                  ],
                  onChanged: (val) => setDialogState(() => selectedMoveTo = val),
                ),
              ] else
                const Text('Items will remain as unassigned add-ons.', style: TextStyle(color: Colors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await owner.deleteAddonCategory(category['id'], selectedMoveTo);
                  if (_selectedCategoryId == category['id']) {
                    setState(() => _selectedCategoryId = null);
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Category deleted')),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Delete', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddEditDialog(BuildContext context, OwnerProvider owner, {Map<String, dynamic>? item}) {
    final l10n = AppLocalizations.of(context);
    final isEdit = item != null;
    final nameCtrl = TextEditingController(text: isEdit ? (item['name_en'] ?? '') : '');
    final priceCtrl = TextEditingController(text: isEdit ? '${item['price'] ?? ''}' : '');
    final piecesCtrl = TextEditingController(text: isEdit ? '${item['pieces'] ?? 1}' : '1');
    final descCtrl = TextEditingController(text: isEdit ? (item['description_en'] ?? '') : '');
    dynamic selectedCatId = isEdit ? item['addon_category_id'] : _selectedCategoryId;
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isEdit ? l10n.translate('edit_addon') : l10n.translate('add_addon')),
          content: SingleChildScrollView(
            child: Form(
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
                  DropdownButtonFormField<dynamic>(
                    value: selectedCatId,
                    decoration: const InputDecoration(labelText: 'Category (Optional)'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('No Category (Unassigned)')),
                      ...owner.addonCategories.map((c) => DropdownMenuItem(
                            value: c['id'],
                            child: Text(c['name']),
                          )),
                    ],
                    onChanged: (val) => setDialogState(() => selectedCatId = val),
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
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.translate('cancel')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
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
                      addonCategoryId: selectedCatId,
                      description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
                    );
                  } else {
                    await owner.createFoodItem(
                      name: nameCtrl.text.trim(),
                      price: double.parse(priceCtrl.text.trim()),
                      pieces: pieces,
                      addonCategoryId: selectedCatId,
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
              child: Text(l10n.translate('save'), style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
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
    final categories = owner.addonCategories;

    // Filter items by category AND visibility
    final filteredItems = allItems.where((item) {
      // 1. Category filter
      if (_selectedCategoryId != null) {
        if (item['addon_category_id'] != _selectedCategoryId) return false;
      }

      // 2. Visibility filter
      final isVisible = item['is_visible'] == true;
      if (_visibilityFilter == 'visible') return isVisible;
      if (_visibilityFilter == 'invisible') return !isVisible;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('extra_addons_management')),
        backgroundColor: AppTheme.primaryOrange,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.create_new_folder),
            tooltip: 'Add Category',
            onPressed: () => _showAddCategoryDialog(context, owner),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryOrange,
        onPressed: () => _showAddEditDialog(context, owner),
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(l10n.translate('add_addon'), style: const TextStyle(color: Colors.white)),
      ),
      body: Column(
        children: [
          // 1. Horizontal Category Chips Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: Colors.white,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('All Categories (${allItems.length})'),
                    selected: _selectedCategoryId == null,
                    selectedColor: AppTheme.primaryOrange,
                    labelStyle: TextStyle(
                      color: _selectedCategoryId == null ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.bold,
                    ),
                    onSelected: (_) => setState(() => _selectedCategoryId = null),
                  ),
                  const SizedBox(width: 8),
                  ...categories.map((cat) {
                    final isSelected = _selectedCategoryId == cat['id'];
                    final count = allItems.where((i) => i['addon_category_id'] == cat['id']).length;
                    final isCatVisible = cat['is_visible'] != false;

                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onLongPress: () {
                          // Category actions sheet
                          showModalBottomSheet(
                            context: context,
                            builder: (ctx) => SafeArea(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ListTile(
                                    leading: const Icon(Icons.edit),
                                    title: Text('Rename "${cat['name']}"'),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      _showAddCategoryDialog(context, owner, category: cat);
                                    },
                                  ),
                                  ListTile(
                                    leading: Icon(isCatVisible ? Icons.visibility_off : Icons.visibility),
                                    title: Text(isCatVisible ? 'Make Category Invisible' : 'Make Category Visible'),
                                    onTap: () async {
                                      Navigator.pop(ctx);
                                      await owner.toggleAddonCategoryVisibility(cat['id'], !isCatVisible);
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(Icons.delete, color: Colors.red),
                                    title: Text('Delete "${cat['name']}"', style: const TextStyle(color: Colors.red)),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      _showDeleteCategoryDialog(context, owner, cat);
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                        child: FilterChip(
                          avatar: isCatVisible ? null : const Icon(Icons.visibility_off, size: 14),
                          label: Text('${cat['name']} ($count)'),
                          selected: isSelected,
                          selectedColor: AppTheme.primaryOrange.withValues(alpha: 0.25),
                          checkmarkColor: AppTheme.primaryOrange,
                          onSelected: (_) => setState(() {
                            _selectedCategoryId = isSelected ? null : cat['id'];
                          }),
                        ),
                      ),
                    );
                  }),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: const Text('Add Category'),
                    onPressed: () => _showAddCategoryDialog(context, owner),
                  ),
                ],
              ),
            ),
          ),

          // 2. Visibility Filter Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            color: Colors.grey.shade50,
            child: Row(
              children: [
                Text(
                  'Visibility: ',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  key: const Key('filter_chip_all'),
                  label: const Text('All'),
                  selected: _visibilityFilter == 'all',
                  onSelected: (_) => setState(() => _visibilityFilter = 'all'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  key: const Key('filter_chip_visible'),
                  label: const Text('Visible'),
                  selected: _visibilityFilter == 'visible',
                  onSelected: (_) => setState(() => _visibilityFilter = 'visible'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  key: const Key('filter_chip_invisible'),
                  label: const Text('Hidden'),
                  selected: _visibilityFilter == 'invisible',
                  onSelected: (_) => setState(() => _visibilityFilter = 'invisible'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // 3. Items list
          Expanded(
            child: filteredItems.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 12),
                        Text(
                          'No add-ons matching filter',
                          style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
                    itemCount: filteredItems.length,
                    itemBuilder: (ctx, i) {
                      final item = filteredItems[i];
                      final isVisible = item['is_visible'] == true;
                      final pieces = int.tryParse('${item['pieces'] ?? 1}') ?? 1;
                      final price = double.tryParse('${item['price'] ?? 0}') ?? 0.0;
                      final catName = item['addon_category_name'] ?? item['category_name'];

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        child: ListTile(
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item['name_en'] ?? '',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                              ),
                              if (catName != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    catName,
                                    style: TextStyle(fontSize: 10, color: Colors.blue.shade800, fontWeight: FontWeight.bold),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(
                                '₹${price.toStringAsFixed(2)} for $pieces pc${pieces > 1 ? 's' : ''}',
                                style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.primaryOrange),
                              ),
                              if (item['description_en'] != null && item['description_en'].toString().isNotEmpty)
                                Text(item['description_en']),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(
                                  isVisible ? Icons.visibility : Icons.visibility_off,
                                  color: isVisible ? Colors.green : Colors.grey,
                                ),
                                tooltip: isVisible ? 'Make Hidden' : 'Make Visible',
                                onPressed: () async {
                                  await owner.toggleAddonVisibility(item['id'], !isVisible);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit, size: 20),
                                onPressed: () => _showAddEditDialog(context, owner, item: item),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                                onPressed: () => _confirmDelete(context, owner, item),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
