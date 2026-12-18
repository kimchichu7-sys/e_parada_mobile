import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _graceCtrl = TextEditingController();
  final _noShowCtrl = TextEditingController();
  final _downpaymentCtrl = TextEditingController();
  final _platformFeeCtrl = TextEditingController();
  final _maxVehiclesCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _graceCtrl.dispose();
    _noShowCtrl.dispose();
    _downpaymentCtrl.dispose();
    _platformFeeCtrl.dispose();
    _maxVehiclesCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await AuthService.requireToken();
      final response = await ApiClient.get(
        'admin/settings',
        headers: AuthService.bearerHeaders(token),
      );
      ApiClient.requireStatus(response, const {200});
      final settings =
          ApiClient.decodeObject(response)['settings'] as Map? ?? {};
      if (!mounted) return;
      _graceCtrl.text =
          '${settings['default_grace_period_minutes'] ?? 15}';
      _noShowCtrl.text = '${settings['no_show_timeout_minutes'] ?? 60}';
      _downpaymentCtrl.text = '${settings['downpayment_hours'] ?? 1}';
      _platformFeeCtrl.text = '${settings['platform_fee_percent'] ?? 0}';
      _maxVehiclesCtrl.text = '${settings['max_vehicles_per_driver'] ?? 3}';
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final token = await AuthService.requireToken();
      final response = await ApiClient.patchJson(
        'admin/settings',
        headers: AuthService.bearerHeaders(token),
        body: {
          'default_grace_period_minutes': int.parse(_graceCtrl.text.trim()),
          'no_show_timeout_minutes': int.parse(_noShowCtrl.text.trim()),
          'downpayment_hours': int.parse(_downpaymentCtrl.text.trim()),
          'platform_fee_percent': double.parse(_platformFeeCtrl.text.trim()),
          'max_vehicles_per_driver': int.parse(_maxVehiclesCtrl.text.trim()),
        },
      );
      ApiClient.requireStatus(response, const {200});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Platform policy settings saved successfully.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to save settings: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Platform Policy Settings'),
        actions: [
          IconButton(
            tooltip: 'Reload settings',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
              ),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text(
                    'Adjust E-Parada operational policies dynamically across both mobile and web without redeploying code.',
                    style: TextStyle(fontSize: 13.5),
                  ),
                  const SizedBox(height: 18),
                  _numField(
                    controller: _graceCtrl,
                    label: 'Default Overstay Grace Period (minutes)',
                    hint: '0 - 180 (e.g., 15 or 30)',
                    icon: Icons.timer_outlined,
                    min: 0,
                    max: 180,
                  ),
                  const SizedBox(height: 14),
                  _numField(
                    controller: _noShowCtrl,
                    label: 'No-Show Auto-Cancel Timeout (minutes)',
                    hint: '10 - 240 (default: 60)',
                    icon: Icons.event_busy_outlined,
                    min: 10,
                    max: 240,
                  ),
                  const SizedBox(height: 14),
                  _numField(
                    controller: _downpaymentCtrl,
                    label: 'Mandatory Downpayment (hours)',
                    hint: '0 - 12 (default: 1)',
                    icon: Icons.payments_outlined,
                    min: 0,
                    max: 12,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _platformFeeCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Platform Service Fee (%)',
                      helperText:
                          'Commission rate for platform sustainability (0 - 50%)',
                      prefixIcon: Icon(Icons.percent_rounded),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final parsed = double.tryParse(value?.trim() ?? '');
                      if (parsed == null || parsed < 0 || parsed > 50) {
                        return 'Enter a percentage between 0 and 50.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _numField(
                    controller: _maxVehiclesCtrl,
                    label: 'Max Registered Vehicles per Driver',
                    hint: '1 - 10 (default: 3)',
                    icon: Icons.directions_car_outlined,
                    min: 1,
                    max: 10,
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _saving ? 'Saving...' : 'Save Platform Policies',
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _numField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required int min,
    required int max,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        prefixIcon: Icon(icon),
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        final parsed = int.tryParse(value?.trim() ?? '');
        if (parsed == null || parsed < min || parsed > max) {
          return 'Enter a whole number between $min and $max.';
        }
        return null;
      },
    );
  }
}
