import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';

class OwnerReportsScreen extends StatefulWidget {
  const OwnerReportsScreen({super.key});

  @override
  State<OwnerReportsScreen> createState() => _OwnerReportsScreenState();
}

class _OwnerReportsScreenState extends State<OwnerReportsScreen> {
  late String _selectedDate;
  List<dynamic> _ordersForDate = [];
  bool _isLoadingOrders = false;
  String? _ordersError;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = _formatDate(now);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInitialData();
    });
  }

  String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _loadInitialData() async {
    final owner = Provider.of<OwnerProvider>(context, listen: false);
    await owner.loadDailyReports();
    await _fetchOrdersForDate(_selectedDate);
  }

  Future<void> _fetchOrdersForDate(String date) async {
    setState(() {
      _isLoadingOrders = true;
      _ordersError = null;
    });

    try {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      final orders = await owner.getOrdersByDate(date);
      if (mounted) {
        setState(() {
          _ordersForDate = orders;
          _isLoadingOrders = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _ordersError = e.toString();
          _isLoadingOrders = false;
        });
      }
    }
  }

  Future<void> _pickDate() async {
    DateTime initial = DateTime.tryParse(_selectedDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked != null) {
      final formatted = _formatDate(picked);
      if (formatted != _selectedDate) {
        setState(() {
          _selectedDate = formatted;
        });
        await _fetchOrdersForDate(formatted);
      }
    }
  }

  Map<String, dynamic> _computeSummaryForSelectedDate(List<dynamic> reports) {
    // If the daily reports array has an entry for _selectedDate, use it.
    for (final rep in reports) {
      final repDate = rep['service_date'] != null
          ? rep['service_date'].toString().split('T')[0]
          : '';
      if (repDate == _selectedDate) {
        return {
          'gross': double.tryParse('${rep['gross_order_value']}') ?? 0.0,
          'collected': double.tryParse('${rep['collected_sales']}') ?? 0.0,
          'total': rep['total_orders'] ?? 0,
          'delivered': rep['delivered_orders'] ?? 0,
          'cancelled': rep['cancelled_orders'] ?? 0,
        };
      }
    }

    // Otherwise calculate dynamically from _ordersForDate
    double gross = 0;
    double collected = 0;
    int total = _ordersForDate.length;
    int delivered = 0;
    int cancelled = 0;

    for (final o in _ordersForDate) {
      final status = (o['order_status'] ?? o['status'] ?? '').toString().toLowerCase();
      final price = double.tryParse('${o['total_amount'] ?? o['total_price']}') ?? 0.0;
      final payStatus = (o['payment_status'] ?? '').toString().toLowerCase();

      gross += price;
      if (status == 'delivered') {
        delivered++;
      } else if (status == 'cancelled') {
        cancelled++;
      }

      if (payStatus == 'paid') {
        collected += price;
      }
    }

    return {
      'gross': gross,
      'collected': collected,
      'total': total,
      'delivered': delivered,
      'cancelled': cancelled,
    };
  }

  Color _getStatusColor(String? status) {
    switch (status?.toLowerCase()) {
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      case 'pending':
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final owner = Provider.of<OwnerProvider>(context);
    final summary = _computeSummaryForSelectedDate(owner.reports);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('daily_reports')),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await owner.loadDailyReports();
          await _fetchOrdersForDate(_selectedDate);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Date Selector Bar
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.calendar_today, color: AppTheme.primaryOrange, size: 20),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.translate('orders_for_date'),
                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                            Text(
                              _selectedDate,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ],
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.edit_calendar, size: 16),
                      label: Text(l10n.translate('change_date')),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Date Summary Metrics Card
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              color: Colors.grey.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${l10n.translate('daily_reports')}: $_selectedDate',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${summary['total']} Orders',
                            style: TextStyle(
                              color: Colors.blue.shade900,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricTile(
                            l10n.translate('gross_value'),
                            '₹${(summary['gross'] as double).toStringAsFixed(0)}',
                            Colors.black87,
                          ),
                        ),
                        Expanded(
                          child: _buildMetricTile(
                            l10n.translate('collected_sales'),
                            '₹${(summary['collected'] as double).toStringAsFixed(0)}',
                            AppTheme.accentGreen,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricTile(
                            l10n.translate('status_delivered'),
                            '${summary['delivered']}',
                            Colors.grey.shade700,
                          ),
                        ),
                        Expanded(
                          child: _buildMetricTile(
                            l10n.translate('status_cancelled'),
                            '${summary['cancelled']}',
                            Colors.red.shade400,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Section Title
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${l10n.translate('orders_for_date')} (${_ordersForDate.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                if (_isLoadingOrders)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Orders list / Loading / Error / Empty States
            if (_isLoadingOrders && _ordersForDate.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_ordersError != null)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Text(
                      l10n.translate('failed_to_load_orders'),
                      style: TextStyle(color: Colors.red.shade900),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: () => _fetchOrdersForDate(_selectedDate),
                      child: Text(l10n.translate('retry')),
                    ),
                  ],
                ),
              )
            else if (_ordersForDate.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.inbox_outlined, size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 8),
                      Text(
                        l10n.translate('no_orders_for_date'),
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 15),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._ordersForDate.map((order) {
                final status = (order['order_status'] ?? order['status'] ?? 'pending').toString();
                final payStatus = (order['payment_status'] ?? 'pending').toString();
                final payMethod = (order['payment_method'] ?? 'COD').toString();
                final customerName = order['customer_name'] ?? 'Customer';
                final customerPhone = order['customer_phone'] ?? '';
                final totalPrice = double.tryParse('${order['total_amount'] ?? order['total_price']}') ?? 0.0;
                final items = (order['items'] as List<dynamic>?) ?? [];
                final createdAt = order['created_at'] != null
                    ? order['created_at'].toString()
                    : '';

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  elevation: 1.5,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Order #${order['id']}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _getStatusColor(status).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                status.toUpperCase(),
                                style: TextStyle(
                                  color: _getStatusColor(status),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$customerName ${customerPhone.isNotEmpty ? '($customerPhone)' : ''}',
                          style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
                        ),
                        if (createdAt.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            createdAt.length > 19 ? createdAt.substring(0, 19).replaceAll('T', ' ') : createdAt,
                            style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
                          ),
                        ],
                        const Divider(height: 16),
                        if (items.isNotEmpty) ...[
                          Text(
                            '${l10n.translate('total_items')}:',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          ...items.map((item) {
                            final name = item['item_name'] ?? 'Item';
                            final qty = item['quantity'] ?? 1;
                            final price = item['unit_price'] ?? '';
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '• $name x $qty',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  if (price != null && '$price'.isNotEmpty)
                                    Text('₹$price', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                                ],
                              ),
                            );
                          }),
                          const Divider(height: 16),
                        ],
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Payment: $payMethod ($payStatus)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: payStatus.toLowerCase() == 'paid' ? Colors.green.shade700 : Colors.orange.shade800,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '₹${totalPrice.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: AppTheme.accentGreen,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Colors.grey),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }
}
