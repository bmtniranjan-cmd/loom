import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/user_model.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_dropdown.dart';
import '../../widgets/custom_text_field.dart';

class AdminUserApprovalsScreen extends StatefulWidget {
  const AdminUserApprovalsScreen({super.key});

  @override
  State<AdminUserApprovalsScreen> createState() =>
      _AdminUserApprovalsScreenState();
}

class _AdminUserApprovalsScreenState extends State<AdminUserApprovalsScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;

  List<UserModel> _allUsers = [];
  String _filterStatus = 'all'; // 'all', 'pending', 'approved', 'rejected'
  String _searchQuery = '';
  bool _isLoading = true;
  String? _busyUserId;

  final List<String> _roles = ['customer', 'farmer', 'admin'];
  final List<String> _statuses = ['pending', 'approved', 'rejected'];

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    try {
      final response = await _supabase
          .from('profiles')
          .select()
          .order('created_at', ascending: false);

      final list = (response as List)
          .map((row) => UserModel.fromMap(Map<String, dynamic>.from(row)))
          .toList();

      if (mounted) {
        setState(() {
          _allUsers = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading users: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        _showSnack('Failed to load users: $e', isError: true);
      }
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  Future<void> _updateStatus(UserModel user, String newStatus) async {
    setState(() => _busyUserId = user.id);
    try {
      await _supabase
          .from('profiles')
          .update({'status': newStatus})
          .eq('id', user.id);

      if (mounted) {
        setState(() {
          final index = _allUsers.indexWhere((u) => u.id == user.id);
          if (index != -1) {
            _allUsers[index] = user.copyWith(status: newStatus);
          }
          _busyUserId = null;
        });
        _showSnack('${user.fullName} marked as ${newStatus.toUpperCase()}');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busyUserId = null);
        _showSnack('Status update failed: $e', isError: true);
      }
    }
  }

  Future<void> _callUser(UserModel user) async {
    final cleanPhone = user.phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleanPhone.isEmpty) {
      _showSnack('No valid phone number found', isError: true);
      return;
    }

    final uri = Uri(scheme: 'tel', path: cleanPhone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      _showSnack('Could not open phone dialer', isError: true);
    }
  }

  Future<void> _showEditUserDialog(UserModel user) async {
    final nameCtrl = TextEditingController(text: user.fullName);
    final phoneCtrl = TextEditingController(text: user.phone);
    final emailCtrl = TextEditingController(text: user.email);
    final addressCtrl = TextEditingController(text: user.address);
    final cityCtrl = TextEditingController(text: user.city);
    final newPasswordCtrl = TextEditingController();

    String selectedRole = _roles.contains(user.role) ? user.role : 'customer';
    String selectedStatus = _statuses.contains(user.status)
        ? user.status
        : 'pending';
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                'Edit User - ${user.fullName}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 340,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomDropdown<String>(
                        labelText: 'Role',
                        value: selectedRole,
                        items: _roles,
                        itemLabelBuilder: (r) => r.toUpperCase(),
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => selectedRole = v);
                          }
                        },
                      ),
                      CustomDropdown<String>(
                        labelText: 'Approval Status',
                        value: selectedStatus,
                        items: _statuses,
                        itemLabelBuilder: (s) => s.toUpperCase(),
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => selectedStatus = v);
                          }
                        },
                      ),
                      CustomTextField(
                        controller: nameCtrl,
                        label: 'Full Name',
                        icon: Icons.person_outline,
                      ),
                      CustomTextField(
                        controller: phoneCtrl,
                        label: 'Phone Number',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                      ),
                      CustomTextField(
                        controller: addressCtrl,
                        label: 'Address',
                        icon: Icons.home_outlined,
                      ),
                      CustomTextField(
                        controller: cityCtrl,
                        label: 'City',
                        icon: Icons.location_city_outlined,
                      ),
                      CustomTextField(
                        controller: emailCtrl,
                        label: 'Email Address',
                        icon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      CustomTextField(
                        controller: newPasswordCtrl,
                        label: 'New Password (Optional)',
                        hint: 'Leave blank to keep current password',
                        icon: Icons.lock_reset_outlined,
                        isPassword: true,
                        bottomSpace: 4,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(dCtx),
                  child: const Text('Cancel'),
                ),
                CustomButton(
                  text: 'Save',
                  width: 95,
                  isLoading: isSaving,
                  onPressed: () async {
                    final updatedEmail = emailCtrl.text.trim();
                    final newPass = newPasswordCtrl.text.trim();

                    if (nameCtrl.text.trim().isEmpty || updatedEmail.isEmpty) {
                      _showSnack('Name and email are required', isError: true);
                      return;
                    }
                    if (newPass.isNotEmpty && newPass.length < 6) {
                      _showSnack(
                        'New password must be at least 6 characters',
                        isError: true,
                      );
                      return;
                    }

                    setDialogState(() => isSaving = true);

                    try {
                      final updatedUser = user.copyWith(
                        fullName: nameCtrl.text.trim(),
                        phone: phoneCtrl.text.trim(),
                        email: updatedEmail,
                        address: addressCtrl.text.trim(),
                        city: cityCtrl.text.trim(),
                        role: selectedRole,
                        status: selectedStatus,
                      );

                      // 1. Update profiles table
                      await _supabase
                          .from('profiles')
                          .update(updatedUser.toUpdateJson())
                          .eq('id', user.id);

                      // 2. If email changed or new password entered, call Edge Function
                      final emailChanged = updatedEmail != user.email;
                      if (emailChanged || newPass.isNotEmpty) {
                        await _supabase.functions.invoke(
                          'admin-update-user',
                          body: {
                            'user_id': user.id,
                            if (emailChanged) 'email': updatedEmail,
                            if (newPass.isNotEmpty) 'password': newPass,
                          },
                        );
                      }

                      if (mounted) {
                        setState(() {
                          final idx = _allUsers.indexWhere(
                            (u) => u.id == user.id,
                          );
                          if (idx != -1) {
                            _allUsers[idx] = updatedUser;
                          }
                        });
                      }

                      if (dCtx.mounted) Navigator.pop(dCtx);
                      _showSnack('User details updated');
                    } catch (e) {
                      setDialogState(() => isSaving = false);
                      _showSnack('Update failed: $e', isError: true);
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    addressCtrl.dispose();
    cityCtrl.dispose();
    newPasswordCtrl.dispose();
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleUsers = _allUsers.where((u) {
      final matchesStatus =
          _filterStatus == 'all' || u.status.toLowerCase() == _filterStatus;
      final q = _searchQuery.trim().toLowerCase();
      final matchesQuery =
          q.isEmpty ||
          u.fullName.toLowerCase().contains(q) ||
          u.phone.toLowerCase().contains(q) ||
          u.email.toLowerCase().contains(q) ||
          u.city.toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Approvals & Profiles'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadUsers),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Search by name, phone, email or city...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                isDense: true,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: ['all', 'pending', 'approved', 'rejected'].map((tab) {
                final selected = _filterStatus == tab;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(tab.toUpperCase()),
                    selected: selected,
                    onSelected: (_) => setState(() => _filterStatus = tab),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : visibleUsers.isEmpty
                ? const Center(child: Text('No users found'))
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: visibleUsers.length,
                    itemBuilder: (context, index) {
                      final user = visibleUsers[index];
                      final isBusy = _busyUserId == user.id;
                      final badgeColor = _statusColor(user.status);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      user.fullName,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeColor.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: badgeColor),
                                    ),
                                    child: Text(
                                      user.status.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: badgeColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${user.role.toUpperCase()} • ${user.phone} • ${user.city}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                              Text(
                                '${user.email} • ${user.address}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: isBusy
                                        ? null
                                        : () => _updateStatus(user, 'approved'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(Icons.check, size: 15),
                                    label: const Text(
                                      'Approve',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: isBusy
                                        ? null
                                        : () => _updateStatus(user, 'rejected'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(Icons.close, size: 15),
                                    label: const Text(
                                      'Reject',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => _callUser(user),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(Icons.call, size: 15),
                                    label: const Text(
                                      'Call',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: isBusy
                                        ? null
                                        : () => _showEditUserDialog(user),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(Icons.edit, size: 15),
                                    label: const Text(
                                      'Edit',
                                      style: TextStyle(fontSize: 12),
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
        ],
      ),
    );
  }
}
