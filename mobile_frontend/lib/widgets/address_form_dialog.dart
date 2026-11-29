import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../providers/customer_provider.dart';

class AddressFormDialog extends StatefulWidget {
  final Map<String, dynamic>? addressToEdit;
  final Function(Map<String, dynamic> savedAddress)? onAddressSaved;

  const AddressFormDialog({
    super.key,
    this.addressToEdit,
    this.onAddressSaved,
  });

  @override
  State<AddressFormDialog> createState() => _AddressFormDialogState();
}

class _AddressFormDialogState extends State<AddressFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _recipientController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late final TextEditingController _landmarkController;
  bool _isDefault = false;
  bool _isSubmitting = false;

  bool get _isEditing => widget.addressToEdit != null;

  @override
  void initState() {
    super.initState();
    final addr = widget.addressToEdit;
    _recipientController = TextEditingController(text: addr?['recipient_name'] ?? '');
    _phoneController = TextEditingController(text: addr?['phone'] ?? '');
    _addressController = TextEditingController(text: addr?['address_line'] ?? '');
    _landmarkController = TextEditingController(text: addr?['landmark'] ?? '');
    _isDefault = addr?['is_default'] == true;
  }

  @override
  void dispose() {
    _recipientController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _landmarkController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final cust = Provider.of<CustomerProvider>(context, listen: false);
    final recipient = _recipientController.text.trim();
    final phone = _phoneController.text.trim();
    final addressLine = _addressController.text.trim();
    final landmark = _landmarkController.text.trim();

    try {
      if (_isEditing) {
        final id = widget.addressToEdit!['id'];
        await cust.updateAddress(
          id: id,
          recipientName: recipient,
          phone: phone,
          addressLine: addressLine,
          landmark: landmark.isNotEmpty ? landmark : null,
          isDefault: _isDefault,
        );
      } else {
        await cust.addAddress(
          recipientName: recipient,
          phone: phone,
          addressLine: addressLine,
          landmark: landmark.isNotEmpty ? landmark : null,
          isDefault: _isDefault,
        );
      }

      if (mounted) {
        final savedAddr = cust.addresses.isNotEmpty ? cust.addresses.first : null;
        if (widget.onAddressSaved != null && savedAddr != null) {
          widget.onAddressSaved!(savedAddr);
        }
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEditing ? 'Address updated successfully' : 'Address saved successfully'),
            backgroundColor: AppTheme.accentGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Delivery Address' : 'Add Delivery Address'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _recipientController,
                decoration: const InputDecoration(
                  labelText: 'Recipient Name *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Recipient name is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Contact Phone *',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Phone number is required';
                  }
                  if (val.trim().length < 8) {
                    return 'Please enter a valid phone number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Address Details *',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Address line is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _landmarkController,
                decoration: const InputDecoration(
                  labelText: 'Landmark (Optional)',
                  prefixIcon: Icon(Icons.near_me_outlined),
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Set as default address', style: TextStyle(fontSize: 14)),
                value: _isDefault,
                onChanged: _isSubmitting ? null : (val) => setState(() => _isDefault = val ?? false),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryOrange,
          ),
          child: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(_isEditing ? 'Update Address' : 'Save Address'),
        ),
      ],
    );
  }
}
