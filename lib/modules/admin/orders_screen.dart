import 'package:flutter/material.dart';
import '../../../services/database_service.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  static const double _deliveryFee = 80.0;
  final DatabaseService _dbService = DatabaseService();

  List _orders = [];
  bool _isLoading = true;
  String _selectedStatus = 'All';

  final List<String> _statuses = ['All', 'Pending', 'Ready', 'Completed'];

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() => _isLoading = true);
    try {
      final response = await _dbService.getDataWithJoin(
        'orders',
        selectQuery:
            '*, master_items(name, unit), profiles!orders_customer_id_fkey(full_name, phone, address, city)',
      );

      final list = response.map((e) => Map<String, dynamic>.from(e)).toList();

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
      debugPrint('Error loading admin orders: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load orders: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Bill / Group අනුව orders group කිරීම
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
      final profile = first['profiles'];

      double itemsSubtotal = 0;
      for (final item in items) {
        final total =
            (item['total_price'] as num?)?.toDouble() ??
            (((item['quantity'] as num?)?.toDouble() ?? 0.0) *
                ((item['unit_price'] as num?)?.toDouble() ?? 0.0));
        itemsSubtotal += total;
      }

      final billTotal = itemsSubtotal + _deliveryFee;

      // Bill එකේ status: සියල්ල Completed නම් Completed, නැත්නම් Ready/Pending
      final allCompleted = items.every(
        (i) => (i['status'] ?? 'Pending').toString() == 'Completed',
      );
      final allReady = items.every(
        (i) => (i['status'] ?? 'Pending').toString() == 'Ready',
      );
      final billStatus = allCompleted
          ? 'Completed'
          : allReady
          ? 'Ready'
          : (first['status'] ?? 'Pending').toString();

      bills.add({
        'groupKey': groupKey,
        'billNo':
            first['bill_no']?.toString() ??
            'BILL-${groupKey.substring(0, groupKey.length >= 8 ? 8 : groupKey.length).toUpperCase()}',
        'customerName': profile?['full_name']?.toString() ?? 'Customer',
        'phone': profile?['phone']?.toString() ?? '-',
        'address': [
          profile?['address']?.toString() ?? '',
          profile?['city']?.toString() ?? '',
        ].where((s) => s.trim().isNotEmpty).join(', '),
        'createdAt': first['created_at']?.toString() ?? '',
        'status': billStatus,
        'itemsSubtotal': itemsSubtotal,
        'deliveryFee': _deliveryFee,
        'billTotal': billTotal,
        'items': items,
      });
    });

    // අලුත් bills මුලට
    bills.sort(
      (a, b) => (b['createdAt'] as String).compareTo(a['createdAt'] as String),
    );

    if (_selectedStatus == 'All') return bills;

    return bills.where((b) {
      return b['status'].toString() == _selectedStatus;
    }).toList();
  }

  Future<void> _showEditQtyDialog(Map<String, dynamic> order) async {
    final orderId = order['id'].toString();
    final itemName = order['master_items']?['name'] ?? 'Item';
    final unit = order['master_items']?['unit'] ?? 'kg';
    final currentQty = (order['quantity'] as num?)?.toDouble() ?? 0.0;
    final unitPrice = (order['unit_price'] as num?)?.toDouble() ?? 0.0;

    final qtyController = TextEditingController(text: currentQty.toString());

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit Qty - $itemName'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Unit Price: Rs. ${unitPrice.toStringAsFixed(2)} / $unit',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: qtyController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'New Quantity ($unit)',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final newQty = double.tryParse(qtyController.text.trim());
    if (newQty == null || newQty <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter a valid positive quantity.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    try {
      final newTotalPrice = newQty * unitPrice;

      await _dbService.updateData('orders', orderId, {
        'quantity': newQty,
        'total_price': newTotalPrice,
      });

      await _loadOrders();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Quantity & bill total updated!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error updating quantity: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Update failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // සම්පූර්ණ බිලේම ඇති සියලුම items වල status එක එකවර update කිරීම
  Future<void> _updateBillStatus(List billItems, String newStatus) async {
    setState(() => _isLoading = true);
    try {
      await Future.wait(
        billItems.map(
          (item) => _dbService.updateData('orders', item['id'].toString(), {
            'status': newStatus,
          }),
        ),
      );

      await _loadOrders();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Bill status updated to $newStatus!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error updating bill status: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Bill status update failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Ready':
        return Colors.orange.shade700;
      case 'Completed':
        return Colors.green.shade700;
      default:
        return Colors.blueGrey.shade700;
    }
  }

  // එකම size එකකින් පවතින පිළිවෙළ status button
  Widget _buildStatusButton({
    required String label,
    required String currentStatus,
    required Color activeColor,
    required VoidCallback onPressed,
  }) {
    final isCurrent = currentStatus == label;
    return Expanded(
      child: SizedBox(
        height: 38,
        child: Material(
          color: isCurrent ? activeColor : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: activeColor, width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isCurrent ? null : onPressed,
            child: Center(
              child: Text(
                isCurrent ? '✓ $label' : label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isCurrent ? Colors.white : activeColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bills = _groupedBills;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Admin Bills & Weighing'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadOrders),
        ],
      ),
      body: Column(
        children: [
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
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : bills.isEmpty
                ? const Center(
                    child: Text(
                      'No orders found.',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: bills.length,
                    itemBuilder: (context, index) {
                      final bill = bills[index];
                      final items = bill['items'] as List;
                      final itemsSubtotal = (bill['itemsSubtotal'] as double);
                      final deliveryFee = (bill['deliveryFee'] as double);
                      final billTotal = (bill['billTotal'] as double);
                      final billStatus = bill['status'].toString();
                      final badgeColor = _getStatusColor(billStatus);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Bill No + Status Badge
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Bill No : ${bill['billNo']}',
                                    style: const TextStyle(
                                      fontSize: 15,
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
                                      color: badgeColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: badgeColor.withValues(
                                          alpha: 0.4,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      billStatus,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: badgeColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),

                              // Customer Details
                              Text(
                                bill['customerName'],
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                'Phone: ${bill['phone']}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                              if ((bill['address'] as String).isNotEmpty) ...[
                                Text(
                                  'Address: ${bill['address']}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ],

                              const Divider(height: 18),

                              // Bill Items List (Card tap කළ විට Edit Qty)
                              ...items.map((order) {
                                final itemName =
                                    order['master_items']?['name'] ?? 'Item';
                                final unit =
                                    order['master_items']?['unit'] ?? 'kg';
                                final qty =
                                    (order['quantity'] as num?)?.toDouble() ??
                                    0.0;
                                final unitPrice =
                                    (order['unit_price'] as num?)?.toDouble() ??
                                    0.0;
                                final totalPrice =
                                    (order['total_price'] as num?)
                                        ?.toDouble() ??
                                    (qty * unitPrice);

                                return InkWell(
                                  onTap: () => _showEditQtyDialog(order),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                itemName,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Qty: $qty $unit × Rs. $unitPrice = Rs. ${totalPrice.toStringAsFixed(2)}',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: Colors.grey.shade800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.edit_outlined,
                                          size: 16,
                                          color: Colors.grey.shade600,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),

                              const Divider(height: 14),

                              // Items Total + Delivery Charge (Rs. 80.00) + Bill Total
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Items (${items.length})',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                  Text(
                                    'Rs. ${itemsSubtotal.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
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
                                    'Rs. ${deliveryFee.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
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

                              const SizedBox(height: 14),

                              // Bill-level Status Action Buttons
                              Row(
                                children: [
                                  _buildStatusButton(
                                    label: 'Pending',
                                    currentStatus: billStatus,
                                    activeColor: Colors.blueGrey.shade700,
                                    onPressed: () =>
                                        _updateBillStatus(items, 'Pending'),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildStatusButton(
                                    label: 'Ready',
                                    currentStatus: billStatus,
                                    activeColor: Colors.orange.shade700,
                                    onPressed: () =>
                                        _updateBillStatus(items, 'Ready'),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildStatusButton(
                                    label: 'Completed',
                                    currentStatus: billStatus,
                                    activeColor: Colors.green.shade700,
                                    onPressed: () =>
                                        _updateBillStatus(items, 'Completed'),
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
        ],
      ),
    );
  }
}
