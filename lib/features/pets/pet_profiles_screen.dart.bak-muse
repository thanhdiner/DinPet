import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';

/// Màn hình quản lý hồ sơ thú cưng cá nhân của khách hàng.
class PetProfilesScreen extends StatefulWidget {
  const PetProfilesScreen({super.key});

  @override
  State<PetProfilesScreen> createState() => _PetProfilesScreenState();
}

class _PetProfilesScreenState extends State<PetProfilesScreen> {
  List<BusinessRecord> _livePets = const [];
  bool _loading = false;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      if (DinPetScope.read(context).liveMode) {
        _loadLivePets();
      }
    }
  }

  Future<void> _loadLivePets() async {
    final controller = DinPetScope.read(context);
    if (!controller.liveMode) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await controller.loadJavaCustomerPets();
      if (!mounted) return;
      setState(() {
        _livePets = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = dinPetErrorMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _openPetForm({BusinessRecord? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: DinPetPalette.paper,
      builder: (_) => _PetFormSheet(existing: existing),
    );
    if (saved == true && mounted) {
      if (DinPetScope.read(context).liveMode) {
        await _loadLivePets();
      } else {
        setState(() {});
      }
    }
  }

  Future<void> _deletePet(BusinessRecord pet) async {
    final controller = DinPetScope.read(context);
    if (controller.liveMode) {
      try {
        await controller.deleteJavaCustomerPet(pet.id);
        if (!mounted) return;
        await _loadLivePets();
      } catch (e) {
        if (!mounted) return;
        showDinPetToast(context, dinPetErrorMessage(e), isError: true);
      }
    } else {
      DinPetFeatureBridge.instance.deleteCustomerPet(pet.id);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    final isLive = controller.liveMode;
    final pets = isLive ? _livePets : DinPetFeatureBridge.instance.customerPets;

    return Scaffold(
      backgroundColor: DinPetPalette.canvas,
      appBar: AppBar(
        backgroundColor: DinPetPalette.canvas,
        foregroundColor: DinPetPalette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leadingWidth: 64,
        leading: Center(
          child: Material(
            color: DinPetPalette.softSurface,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.maybePop(context),
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: DinPetPalette.ink,
                ),
              ),
            ),
          ),
        ),
        title: const Text(
          'Hồ sơ thú cưng',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openPetForm(),
        backgroundColor: DinPetPalette.ink,
        foregroundColor: Colors.white,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Thêm bé',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: isLive && _loading
          ? const Center(child: CircularProgressIndicator())
          : isLive && _error != null
              ? DinPetErrorState(message: _error!, onRetry: _loadLivePets)
              : pets.isEmpty
                  ? DinPetEmptyState(
              icon: Icons.pets_rounded,
              title: 'Chưa có hồ sơ thú cưng',
              subtitle:
                  'Lưu thông tin giống, cân nặng và lưu ý dị ứng để đặt lịch spa nhanh hơn.',
              action: FilledButton(
                onPressed: () => _openPetForm(),
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.ink,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: const Text(
                  'Thêm hồ sơ đầu tiên',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(
                AppTheme.spacing,
                AppTheme.spacing,
                AppTheme.spacing,
                96,
              ),
              itemCount: pets.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final pet = pets[index];
                final species = pet.fields['species'] ?? 'Thú cưng';
                final breed = pet.fields['breed'] ?? '';
                final weight = pet.fields['weight'] ?? '';
                final notes = pet.fields['notes'] ?? '';
                final isCat = species == 'Mèo';

                return Material(
                  color: DinPetPalette.paper,
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openPetForm(existing: pet),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: isCat
                                    ? DinPetPalette.roseTint
                                    : DinPetPalette.skyTint,
                                child: Icon(
                                  isCat
                                      ? Icons.cruelty_free_rounded
                                      : Icons.pets_rounded,
                                  color: isCat
                                      ? const Color(0xFFC25284)
                                      : const Color(0xFF2E7FB5),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      pet.name,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: DinPetPalette.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        species,
                                        if (breed.isNotEmpty) breed,
                                        if (weight.isNotEmpty) weight,
                                      ].join(' • '),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: DinPetPalette.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Sửa',
                                onPressed: () => _openPetForm(existing: pet),
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 20,
                                  color: DinPetPalette.ink,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Xóa',
                                onPressed: () => _deletePet(pet),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 20,
                                  color: DinPetPalette.ctaRed,
                                ),
                              ),
                            ],
                          ),
                          if (notes.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  size: 14,
                                  color: DinPetPalette.muted,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    notes,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: DinPetPalette.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _PetFormSheet extends StatefulWidget {
  const _PetFormSheet({this.existing});

  final BusinessRecord? existing;

  @override
  State<_PetFormSheet> createState() => _PetFormSheetState();
}

class _PetFormSheetState extends State<_PetFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _breedCtrl;
  late final TextEditingController _weightCtrl;
  late final TextEditingController _notesCtrl;
  late String _species;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _breedCtrl = TextEditingController(
      text: widget.existing?.fields['breed'] ?? '',
    );
    _weightCtrl = TextEditingController(
      text: widget.existing?.fields['weight'] ?? '',
    );
    _notesCtrl = TextEditingController(
      text: widget.existing?.fields['notes'] ?? '',
    );
    _species = widget.existing?.fields['species'] ?? 'Chó';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _breedCtrl.dispose();
    _weightCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  InputDecoration _inputDecoration(String label) {
    final radius = BorderRadius.circular(18);
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: DinPetPalette.softSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null
                    ? 'Thêm hồ sơ thú cưng'
                    : 'Cập nhật hồ sơ bé',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: DinPetPalette.ink,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: DinPetPalette.softSurface,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    for (final sp in const ['Chó', 'Mèo'])
                      Expanded(
                        child: Material(
                          color: _species == sp
                              ? DinPetPalette.ink
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(22),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(22),
                            onTap: () => setState(() => _species = sp),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                sp,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: _species == sp
                                      ? Colors.white
                                      : DinPetPalette.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                decoration: _inputDecoration('Tên bé cưng *'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Vui lòng nhập tên bé'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _breedCtrl,
                decoration:
                    _inputDecoration('Giống (VD: Poodle, Anh lông ngắn)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _weightCtrl,
                decoration: _inputDecoration('Cân nặng (VD: 4.5 kg)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: _inputDecoration(
                  'Lưu ý dị ứng, thói quen, vùng nhạy cảm',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: DinPetPalette.ctaRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          if (!_formKey.currentState!.validate()) return;
                          final controller = DinPetScope.read(context);
                          if (controller.liveMode) {
                            setState(() {
                              _saving = true;
                              _error = null;
                            });
                            try {
                              await controller.saveJavaCustomerPet(
                                id: widget.existing?.id,
                                name: _nameCtrl.text,
                                species: _species,
                                breed: _breedCtrl.text,
                                weightKg: _weightCtrl.text,
                                notes: _notesCtrl.text,
                              );
                              if (context.mounted) Navigator.pop(context, true);
                            } catch (e) {
                              if (mounted) {
                                setState(() {
                                  _saving = false;
                                  _error = dinPetErrorMessage(e);
                                });
                              }
                            }
                          } else {
                            DinPetFeatureBridge.instance.saveCustomerPet(
                              id: widget.existing?.id,
                              name: _nameCtrl.text,
                              species: _species,
                              breed: _breedCtrl.text,
                              weight: _weightCtrl.text,
                              notes: _notesCtrl.text,
                            );
                            Navigator.pop(context, true);
                          }
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: DinPetPalette.ink,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Lưu hồ sơ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
