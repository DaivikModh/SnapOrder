import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';

class MenuHistoryScreen extends StatefulWidget {
  const MenuHistoryScreen({super.key});

  @override
  State<MenuHistoryScreen> createState() => _MenuHistoryScreenState();
}

class _MenuHistoryScreenState extends State<MenuHistoryScreen> {
  List<dynamic> _menus = [];
  bool _loading = true;
  String? _error;
  int _page = 1;
  int _totalPages = 1;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory({int page = 1}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      final res = await owner.getMenuHistory(page: page);
      final menus = res['menus'] as List<dynamic>? ?? [];
      final pagination = res['pagination'] as Map<String, dynamic>? ?? {};
      setState(() {
        _menus = menus;
        _page = page;
        _totalPages = (pagination['pages'] as num?)?.toInt() ?? 1;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
  }

  // Group menus by date
  Map<String, List<dynamic>> _groupByDate(List<dynamic> menus) {
    final Map<String, List<dynamic>> grouped = {};
    for (final m in menus) {
      final date = m['menu_date'] != null ? m['menu_date'].toString().split('T')[0] : 'Unknown';
      grouped.putIfAbsent(date, () => []).add(m);
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final grouped = _groupByDate(_menus);
    final dates = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('menu_history')),
        backgroundColor: AppTheme.primaryOrange,
        foregroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadHistory(page: 1),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, style: const TextStyle(color: Colors.red)),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: () => _loadHistory(), child: const Text('Retry')),
                      ],
                    ),
                  )
                : _menus.isEmpty
                    ? Center(
                        child: Text(
                          l10n.translate('no_menu_history'),
                          style: TextStyle(fontSize: 15, color: Colors.grey.shade600),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          ...dates.expand((date) {
                            final dayMenus = grouped[date]!;
                            return [
                              Padding(
                                padding: const EdgeInsets.only(top: 8, bottom: 4),
                                child: Text(
                                  date,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryOrange,
                                  ),
                                ),
                              ),
                              ...dayMenus.map((m) {
                                final isPublished = m['status'] == 'published';
                                final name = m['name_en_snapshot'] ?? 'Daily Thali';
                                final price = m['price'];
                                final itemCount = m['item_count'] ?? 0;
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isPublished ? Icons.check_circle : Icons.edit_note,
                                          color: isPublished ? Colors.green.shade600 : Colors.orange.shade700,
                                          size: 24,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                              const SizedBox(height: 2),
                                              Text(
                                                price != null ? '₹$price • $itemCount item(s)' : '$itemCount item(s)',
                                                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: isPublished ? Colors.green.shade100 : Colors.amber.shade100,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            m['status'].toString().toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: isPublished ? Colors.green.shade800 : Colors.amber.shade900,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ];
                          }),

                          // Pagination
                          if (_totalPages > 1)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.chevron_left),
                                    onPressed: _page > 1 ? () => _loadHistory(page: _page - 1) : null,
                                  ),
                                  Text('Page $_page of $_totalPages'),
                                  IconButton(
                                    icon: const Icon(Icons.chevron_right),
                                    onPressed: _page < _totalPages ? () => _loadHistory(page: _page + 1) : null,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
      ),
    );
  }
}
