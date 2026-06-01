import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_client.dart';
import '../../core/config.dart';
import '../../core/models/patient_models.dart';
import '../../core/providers/patients_provider.dart';

class PatientsScreen extends ConsumerWidget {
  const PatientsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patientsAsync = ref.watch(patientsProvider);
    final search        = ref.watch(patientSearchProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Patients'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SearchBar(
              hintText: 'Search by name or MRN…',
              leading:  const Icon(Icons.search),
              trailing: search.isNotEmpty
                  ? [
                      IconButton(
                        icon:      const Icon(Icons.clear),
                        onPressed: () =>
                            ref.read(patientSearchProvider.notifier).state = '',
                      ),
                    ]
                  : null,
              onChanged: (v) =>
                  ref.read(patientSearchProvider.notifier).state = v,
            ),
          ),
        ),
      ),
      body: patientsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:   (e, _) => _ErrorState(
            message: e.toString(),
            onRetry: () => ref.invalidate(patientsProvider)),
        data:    (patients) => patients.isEmpty
            ? const _EmptyState()
            : _PatientList(patients: patients),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddSheet(context, ref),
        icon:  const Icon(Icons.person_add_outlined),
        label: const Text('Add Patient'),
      ),
    );
  }

  void _showAddSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PatientFormSheet(
        onSaved: () => ref.invalidate(patientsProvider),
      ),
    );
  }
}

// ── Patient list ──────────────────────────────────────────────────────────────

class _PatientList extends StatelessWidget {
  final List<PatientModel> patients;
  const _PatientList({required this.patients});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding:          const EdgeInsets.fromLTRB(16, 12, 16, 88),
      itemCount:        patients.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder:      (_, i) => _PatientCard(patient: patients[i]),
    );
  }
}

class _PatientCard extends ConsumerWidget {
  final PatientModel patient;
  const _PatientCard({required this.patient});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: cs.primaryContainer,
          child: Text(
            patient.name.isNotEmpty ? patient.name[0].toUpperCase() : '?',
            style: TextStyle(
                color: cs.onPrimaryContainer, fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(patient.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          'MRN: ${patient.mrn}  •  DOB: ${_formatDob(patient.dateOfBirth)}',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => _PatientFormSheet(
            patient: patient,
            onSaved: () => ref.invalidate(patientsProvider),
          ),
        ),
      ),
    );
  }

  String _formatDob(String raw) {
    try {
      final dt = DateTime.parse(raw);
      return DateFormat('dd MMM yyyy').format(dt);
    } catch (_) {
      return raw;
    }
  }
}

// ── Add / Edit bottom sheet ───────────────────────────────────────────────────

class _PatientFormSheet extends ConsumerStatefulWidget {
  final PatientModel? patient; // null → add mode
  final VoidCallback  onSaved;
  const _PatientFormSheet({this.patient, required this.onSaved});

  @override
  ConsumerState<_PatientFormSheet> createState() => _PatientFormSheetState();
}

class _PatientFormSheetState extends ConsumerState<_PatientFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _mrnCtrl;
  DateTime? _dob;
  bool _saving = false;

  bool get _isEdit => widget.patient != null;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.patient?.name ?? '');
    _mrnCtrl  = TextEditingController(text: widget.patient?.mrn  ?? '');
    if (widget.patient != null) {
      try {
        _dob = DateTime.parse(widget.patient!.dateOfBirth);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mrnCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: 24, right: 24, top: 24,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Handle
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _isEdit ? 'Edit Patient' : 'Add Patient',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),

          // Name
          TextFormField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Full Name',
              prefixIcon: Icon(Icons.person_outline),
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.words,
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Name is required'
                : null,
          ),
          const SizedBox(height: 16),

          // MRN (add-only)
          if (!_isEdit) ...[
            TextFormField(
              controller: _mrnCtrl,
              decoration: const InputDecoration(
                labelText: 'MRN',
                prefixIcon: Icon(Icons.badge_outlined),
                border: OutlineInputBorder(),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'MRN is required'
                  : null,
            ),
            const SizedBox(height: 16),
          ],

          // Date of birth
          InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(4),
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Date of Birth',
                prefixIcon: Icon(Icons.cake_outlined),
                border: OutlineInputBorder(),
              ),
              child: Text(
                _dob != null
                    ? DateFormat('dd MMM yyyy').format(_dob!)
                    : 'Select date',
                style: TextStyle(
                  color: _dob != null
                      ? Theme.of(context).textTheme.bodyLarge?.color
                      : cs.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Buttons
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(_isEdit ? 'Save Changes' : 'Add Patient'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(1980),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _dob = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_dob == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a date of birth')),
      );
      return;
    }

    setState(() => _saving = true);
    final dio = ref.read(apiClientProvider);
    final dobStr = DateFormat('yyyy-MM-dd').format(_dob!);

    try {
      if (_isEdit) {
        await dio.put(
          '${ApiConfig.patientsEndpoint}/${widget.patient!.patientId}',
          data: {'name': _nameCtrl.text.trim(), 'dateOfBirth': dobStr},
        );
      } else {
        await dio.post(
          ApiConfig.patientsEndpoint,
          data: {
            'name':        _nameCtrl.text.trim(),
            'mrn':         _mrnCtrl.text.trim(),
            'dateOfBirth': dobStr,
          },
        );
      }

      if (mounted) {
        Navigator.pop(context);
        widget.onSaved();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEdit ? 'Patient updated.' : 'Patient added.'),
          ),
        );
      }
    } on Exception catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }
}

// ── States ───────────────────────────────────────────────────────────────────

class _ErrorState extends StatelessWidget {
  final String       message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_outlined, size: 56, color: cs.error),
          const SizedBox(height: 16),
          Text('Failed to load patients',
               style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(message,
               textAlign: TextAlign.center,
               style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onRetry,
            icon:  const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ]),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => const Center(
    child: Text('No patients found.'),
  );
}
