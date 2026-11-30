import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';

class ThaliTemplatesScreen extends StatefulWidget {
  const ThaliTemplatesScreen({super.key});

  @override
  State<ThaliTemplatesScreen> createState() => _ThaliTemplatesScreenState();
}

class _ThaliTemplatesScreenState extends State<ThaliTemplatesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      owner.loadTemplates();
      owner.loadCatalogue();
    });
  }

  void _showTemplateDialog(BuildContext context, OwnerProvider owner, [Map<String, dynamic>? template]) {
    final isEditing = template != null;
    final nameCtrl = TextEditingController(text: template?['name_en'] ?? '');
    final priceCtrl = TextEditingController(text: template != null ? '${template['standard_price']}' : '120');
    final descCtrl = TextEditingController(text: template?['description'] ?? '');

    // Existing components or sensible defaults
    final List<Map<String, dynamic>> components = [];
    if (isEditing && template['components'] != null) {
      for (var c in template['components']) {
        components.add({
          'component_label_en': c['component_label_en'] ?? '',
          'default_quantity': (c['default_quantity'] != null) ? '${c['default_quantity']}' : '1',
          'is_required': c['is_required'] != false,
          'is_modifiable': c['is_modifiable'] != false,
        });
      }
    } else {
      components.addAll([
        {'component_label_en': 'Phulka Roti (4 pcs)', 'default_quantity': '4', 'is_required': true, 'is_modifiable': true},
        {'component_label_en': 'Dry Sabzi', 'default_quantity': '1', 'is_required': true, 'is_modifiable': true},
        {'component_label_en': 'Gravy Sabzi', 'default_quantity': '1', 'is_required': true, 'is_modifiable': true},
        {'component_label_en': 'Dal / Kadhi', 'default_quantity': '1', 'is_required': true, 'is_modifiable': false},
        {'component_label_en': 'Steamed Rice', 'default_quantity': '1', 'is_required': true, 'is_modifiable': true},
      ]);
    }

    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(isEditing ? 'Edit Thali Template' : 'Add Thali Template'),
            content: SizedBox(
              width: MediaQuery.of(ctx).size.width * 0.9,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Template Name *',
                          hintText: 'e.g. Deluxe Gujarati Thali',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a template name' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Selling Price (₹) *',
                          prefixText: '₹ ',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Please enter price';
                          final p = double.tryParse(v.trim());
                          if (p == null || p < 0) return 'Enter a valid non-negative price';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: descCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Description (Optional)',
                          hintText: 'Brief description of what makes this thali special',
                        ),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Included Items / Components',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              setDialogState(() {
                                components.add({
                                  'component_label_en': '',
                                  'default_quantity': '1',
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
                                  initialValue: c['component_label_en'],
                                  decoration: InputDecoration(
                                    labelText: 'Item #${idx + 1}',
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  ),
                                  onChanged: (val) => c['component_label_en'] = val,
                                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 1,
                                child: TextFormField(
                                  initialValue: '${c['default_quantity']}',
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Qty',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                  ),
                                  onChanged: (val) => c['default_quantity'] = val,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                onPressed: () {
                                  setDialogState(() {
                                    components.removeAt(idx);
                                  });
                                },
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
                child: const Text('Cancel'),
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
                        'component_label_en': (c['component_label_en'] as String).trim(),
                        'default_quantity': double.tryParse('${c['default_quantity']}') ?? 1.0,
                        'is_required': c['is_required'] != false,
                        'is_modifiable': c['is_modifiable'] != false,
                      };
                    }).toList();

                    if (isEditing) {
                      await owner.updateTemplate(
                        template['id'],
                        name: nameCtrl.text.trim(),
                        price: price,
                        description: descCtrl.text.trim().isNotEmpty ? descCtrl.text.trim() : null,
                        components: formattedComponents,
                      );
                    } else {
                      await owner.createTemplate(
                        name: nameCtrl.text.trim(),
                        price: price,
                        description: descCtrl.text.trim().isNotEmpty ? descCtrl.text.trim() : null,
                        components: formattedComponents,
                      );
                    }

                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(isEditing ? 'Template updated successfully!' : 'Template created successfully!')),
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
                child: Text(isEditing ? 'Save Changes' : 'Create Template'),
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

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('thali_templates')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryOrange,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(l10n.translate('add_template'), style: const TextStyle(color: Colors.white)),
        onPressed: () => _showTemplateDialog(context, owner),
      ),
      body: RefreshIndicator(
        onRefresh: owner.loadTemplates,
        child: owner.isLoading && owner.templates.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : owner.templates.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.dashboard_customize_outlined, size: 64, color: Colors.grey.shade400),
                          const SizedBox(height: 16),
                          const Text(
                            'No Thali Templates Configured',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Create multiple reusable Thali configurations with custom items and selling prices to quickly create daily menus.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
                            onPressed: () => _showTemplateDialog(context, owner),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Thali Template'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                    itemCount: owner.templates.length,
                    itemBuilder: (context, index) {
                      final t = owner.templates[index];
                      final components = (t['components'] as List<dynamic>? ?? []);
                      final price = double.tryParse('${t['standard_price']}') ?? 0.0;
                      final desc = t['description'] as String?;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          t['name_en'] ?? 'Thali Template',
                                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                                        ),
                                        if (desc != null && desc.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            desc,
                                            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '₹${price.toStringAsFixed(0)}',
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.primaryOrange,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          minimumSize: const Size(64, 32),
                                        ),
                                        onPressed: () => _showTemplateDialog(context, owner, t),
                                        icon: const Icon(Icons.edit, size: 14),
                                        label: const Text('Edit', style: TextStyle(fontSize: 12)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              const Divider(height: 1),
                              const SizedBox(height: 10),
                              const Text(
                                'Components:',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: components.map<Widget>((c) {
                                  final label = c['component_label_en'] ?? '';
                                  final qty = c['default_quantity'] ?? 1;
                                  return Chip(
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: Colors.grey.shade100,
                                    label: Text(
                                      '$label (x$qty)',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
