import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';

class OwnerReportsScreen extends StatelessWidget {
  const OwnerReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final owner = Provider.of<OwnerProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('daily_reports')),
      ),
      body: RefreshIndicator(
        onRefresh: owner.loadDailyReports,
        child: owner.isLoading
            ? const Center(child: CircularProgressIndicator())
            : owner.reports.isEmpty
                ? const Center(child: Text('No sales records recorded yet.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: owner.reports.length,
                    itemBuilder: (context, index) {
                      final rep = owner.reports[index];
                      final dateStr = rep['service_date'] != null
                          ? rep['service_date'].toString().split('T')[0]
                          : '';
                      final gross = double.tryParse('${rep['gross_order_value']}') ?? 0;
                      final collected = double.tryParse('${rep['collected_sales']}') ?? 0;
                      final cancelled = double.tryParse('${rep['cancelled_value']}') ?? 0;
                      final totalOrders = rep['total_orders'] ?? 0;
                      final deliveredOrders = rep['delivered_orders'] ?? 0;
                      final cancelledOrders = rep['cancelled_orders'] ?? 0;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 14),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Date: $dateStr',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.shade50,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '$totalOrders Orders',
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
                                      'Gross Order Value',
                                      '₹${gross.toStringAsFixed(0)}',
                                      Colors.black87,
                                    ),
                                  ),
                                  Expanded(
                                    child: _buildMetricTile(
                                      'Collected Sales',
                                      '₹${collected.toStringAsFixed(0)}',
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
                                      'Delivered Orders',
                                      '$deliveredOrders',
                                      Colors.grey.shade700,
                                    ),
                                  ),
                                  Expanded(
                                    child: _buildMetricTile(
                                      'Cancelled (₹$cancelled)',
                                      '$cancelledOrders',
                                      Colors.red.shade700,
                                    ),
                                  ),
                                ],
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

  Widget _buildMetricTile(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: valueColor),
        ),
      ],
    );
  }
}
