import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../services/database_service.dart';

class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key});

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  static const double _deliveryCharge = 80.0;

  final DatabaseService _dbService = DatabaseService();

  List _orders = [];
  bool _isLoading = true;
  String _selectedStatus = 'All';

  final List<String> _statuses = ['All', 'Pending', 'Ready', 'Completed'];

  @override
  void initState() {
    super.initState();
    _loadMyBills();
  }

  Future<void> _loadMyBills() async {
    setState(() => _isLoading = true);
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      // RLS policy එකෙන් customer_id = auth.uid() filter වුණත්,
      // master_items join කරගෙන customer ගේ orders ලබා ගැනීම
      final response = await _dbService.getDataWithJoin(
        'orders',
        selectQuery: '*, master_items(name, unit)',
      );

      final list = response
          .map((e) => Map<String, dynamic>.from(e))
          .where((o) => o['customer_id']?.toString() == userId)
          .toList();

      list.sort((a, b) {
        final aDate = a['created_at']?.toString() ?? '';
        final bDate = b['created_at']?.toString() ?? '';
        return bDate.compareTo(aDate);
      });

      if (mounted) {
        setState(() {
          _orders = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading customer bills: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load your bills: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Bill / Checkout group අනුව orders group කිරීම
  List get _groupedBills {
    final Map<String, List> groups = {};

    for (final order in _orders) {
      final groupKey =
          (order['order_group_id'] ?? order['bill_no'] ?? order['id'])
              .toString();
      groups.putIfAbsent(groupKey, () => []).add(order);
    }

    final List bills = [];
    groups.forEach((groupKey, items) {
      final first = items.first;

      double itemsTotal = 0;
      for (final item in items) {
        final total =
            (item['total_price'] as num?)?.toDouble() ??
            (((item['quantity'] as num?)?.toDouble() ?? 0.0) *
                ((item['unit_price'] as num?)?.toDouble() ?? 0.0));
        itemsTotal += total;
      }

      final double deliveryCharge = items.isEmpty ? 0.0 : _deliveryCharge;
      final double billTotal = itemsTotal + deliveryCharge;

      final allCompleted = items.every(
        (i) => (i['status'] ?? 'Pending').toString() == 'Completed',
      );
      final anyReady = items.any(
        (i) => (i['status'] ?? 'Pending').toString() == 'Ready',
      );

      final billStatus = allCompleted
          ? 'Completed'
          : anyReady
          ? 'Ready'
          : (first['status'] ?? 'Pending').toString();

      bills.add({
        'groupKey': groupKey,
        'billNo':
            first['bill_no']?.toString() ??
            'BILL-${groupKey.substring(0, groupKey.length >= 8 ? 8 : groupKey.length).toUpperCase()}',
        'createdAt': first['created_at']?.toString() ?? '',
        'status': billStatus,
        'itemsTotal': itemsTotal,
        'deliveryCharge': deliveryCharge,
        'billTotal': billTotal,
        'items': items,
      });
    });

    bills.sort(
      (a, b) => (b['createdAt'] as String).compareTo(a['createdAt'] as String),
    );

    if (_selectedStatus == 'All') return bills;

    return bills.where((b) {
      return b['status'].toString() == _selectedStatus;
    }).toList();
  }

  String _formatDate(String isoDate) {
    if (isoDate.isEmpty) return '';
    try {
      final dt = DateTime.parse(isoDate).toLocal();
      final y = dt.year.toString();
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$y-$m-$d  $hh:$mm';
    } catch (_) {
      return isoDate;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Ready':
        return Colors.orange.shade800;
      case 'Completed':
        return Colors.green.shade700;
      default:
        return Colors.blueGrey.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bills = _groupedBills;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('My Bills & Orders'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadMyBills),
        ],
      ),
      body: Column(
        children: [
          // Status Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: _statuses.map((status) {
                final selected = _selectedStatus == status;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(status),
                    selected: selected,
                    selectedColor: Colors.green,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) {
                      setState(() => _selectedStatus = status);
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          // Bills List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : bills.isEmpty
                ? const Center(
                    child: Text(
                      'No bills found.',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadMyBills,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: bills.length,
                      itemBuilder: (context, index) {
                        final bill = bills[index];
                        final items = bill['items'] as List;
                        final itemsTotal = bill['itemsTotal'] as double;
                        final deliveryCharge = bill['deliveryCharge'] as double;
                        final billTotal = bill['billTotal'] as double;
                        final status = bill['status'].toString();
                        final formattedDate = _formatDate(
                          bill['createdAt'].toString(),
                        );

                        return Card(
                          elevation: 1,
                          color: Colors.white,
                          margin: const EdgeInsets.only(bottom: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Bill Header: Bill No + Status
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      //bill['billNo'],
                                      'Bill No : ${bill['billNo']}',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _statusColor(
                                          status,
                                        ).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        status,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: _statusColor(status),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (formattedDate.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    formattedDate,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],

                                const Divider(height: 18),

                                // Bill Items Table/List
                                ...items.map((item) {
                                  final name =
                                      item['master_items']?['name'] ?? 'Item';
                                  final unit =
                                      item['master_items']?['unit'] ?? 'kg';
                                  final qty =
                                      (item['quantity'] as num?)?.toDouble() ??
                                      0.0;
                                  final unitPrice =
                                      (item['unit_price'] as num?)
                                          ?.toDouble() ??
                                      0.0;
                                  final subtotal =
                                      (item['total_price'] as num?)
                                          ?.toDouble() ??
                                      (qty * unitPrice);

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF0F172A),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${qty.toStringAsFixed(2)} $unit  ×  Rs. ${unitPrice.toStringAsFixed(2)}',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: Colors.grey.shade700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Text(
                                          'Rs. ${subtotal.toStringAsFixed(2)}',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),

                                const Divider(height: 14),

                                // Items Subtotal
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Items Subtotal (${items.length} items)',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                    Text(
                                      'Rs. ${itemsTotal.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),

                                // Delivery Charge (Rs. 80.00)
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Delivery Charge',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                    Text(
                                      'Rs. ${deliveryCharge.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 10),

                                // Final Bill Total
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Bill Total',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    Text(
                                      'Rs. ${billTotal.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green,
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
          ),
        ],
      ),
    );
  }
}
