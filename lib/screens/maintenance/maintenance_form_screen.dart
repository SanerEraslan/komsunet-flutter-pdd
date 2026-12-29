// P-10.2 – Çoklu fotoğraf seçicili, önizlemeli ve admin daire seçimli yeni arıza talebi formu
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../models/apartment_model.dart';
import '../../models/maintenance_request_model.dart';
import '../../providers/app_scope.dart';
import '../../services/storage_service.dart';
import '../../widgets/attachment_preview.dart';
import '../../widgets/confirm_dialog.dart';

class _PickedMaintenanceImage {
  final Uint8List bytes;
  final String fileName;

  const _PickedMaintenanceImage({
    required this.bytes,
    required this.fileName,
  });
}

class MaintenanceFormScreen extends StatefulWidget {
  const MaintenanceFormScreen({super.key});

  @override
  State<MaintenanceFormScreen> createState() => _MaintenanceFormScreenState();
}

class _MaintenanceFormScreenState extends State<MaintenanceFormScreen> {
  static const int _maxImages = 5;
  static const String _commonAreaValue = '__common__';

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _storageService = StorageService();
  final _imagePicker = ImagePicker();

  final List<_PickedMaintenanceImage> _selectedImages = [];
  String _selectedApartmentId = _commonAreaValue;
  String _category = 'Elektrik';
  String _priority = 'medium';
  bool _isPickingImage = false;
  bool _isSubmitting = false;
  String? _submitProgressText;

  static const _categories = [
    'Elektrik',
    'Su Tesisatı',
    'Asansör',
    'Isıtma / Klima',
    'Kapı / Kilit',
    'Ortak Alan',
    'Diğer',
  ];

  bool get _supportsCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final appState = AppScope.read(context);
      final user = appState.authRepository.currentUser;
      if (user != null &&
          appState.authRepository.isAdmin &&
          user.siteId.isNotEmpty) {
        if (appState.adminRepository.blocks.isEmpty) {
          appState.adminRepository.loadBlocks(user.siteId).catchError((_) {});
        }
        if (appState.adminRepository.apartments.isEmpty) {
          appState.adminRepository
              .loadApartments(user.siteId)
              .catchError((_) {});
        }
      }
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  String _priorityLabel(String priority) {
    switch (priority) {
      case 'high':
        return 'Yüksek';
      case 'low':
        return 'Düşük';
      default:
        return 'Orta';
    }
  }

  String _clipText(String text, {int maxLength = 900}) {
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength)}...';
  }

  List<ApartmentModel> _sortedApartments(
    List<ApartmentModel> apartments, [
    Map<String, String> blockNames = const {},
  ]) {
    final list = List<ApartmentModel>.from(apartments);
    list.sort((a, b) {
      final blockA = (blockNames[a.blockId] ?? '').toLowerCase();
      final blockB = (blockNames[b.blockId] ?? '').toLowerCase();
      final blockCmp = blockA.compareTo(blockB);
      if (blockCmp != 0) return blockCmp;
      final numA = int.tryParse(a.doorNumber.replaceAll(RegExp(r'\D'), ''));
      final numB = int.tryParse(b.doorNumber.replaceAll(RegExp(r'\D'), ''));
      if (numA != null && numB != null && numA != numB) {
        return numA.compareTo(numB);
      }
      return a.doorNumber.compareTo(b.doorNumber);
    });
    return list;
  }

  Future<void> _addPickedFiles(List<XFile> files) async {
    final remaining = _maxImages - _selectedImages.length;
    if (remaining <= 0) {
      showMessage(
        context,
        'En fazla $_maxImages fotoğraf ekleyebilirsiniz.',
        isError: true,
      );
      return;
    }

    final added = <_PickedMaintenanceImage>[];
    var skippedTooLarge = 0;
    var skippedEmpty = 0;
    var skippedLimit = 0;
    var skippedReadError = 0;

    for (final file in files) {
      if (added.length >= remaining) {
        skippedLimit++;
        continue;
      }
      Uint8List bytes;
      try {
        bytes = await file.readAsBytes();
      } catch (_) {
        skippedReadError++;
        continue;
      }
      if (bytes.isEmpty) {
        skippedEmpty++;
        continue;
      }
      if (bytes.length > StorageService.maxFileSizeBytes) {
        skippedTooLarge++;
        continue;
      }
      added.add(
        _PickedMaintenanceImage(
          bytes: bytes,
          fileName: file.name.isNotEmpty
              ? file.name
              : 'ariza_${DateTime.now().millisecondsSinceEpoch}.jpg',
        ),
      );
    }

    if (!mounted) return;
    if (added.isNotEmpty) {
      setState(() => _selectedImages.addAll(added));
    }

    final warnings = <String>[];
    if (skippedTooLarge > 0) {
      warnings.add('$skippedTooLarge fotoğraf 10 MB sınırını aştı');
    }
    if (skippedEmpty > 0) {
      warnings.add('$skippedEmpty boş dosya atlandı');
    }
    if (skippedLimit > 0) {
      warnings.add('en fazla $_maxImages fotoğraf seçilebilir');
    }
    if (skippedReadError > 0) {
      warnings.add('$skippedReadError dosya okunamadı');
    }
    if (warnings.isNotEmpty) {
      showMessage(context, '${warnings.join(', ')}.', isError: true);
    }
  }

  Future<void> _pickFromCamera() async {
    if (_isSubmitting || _isPickingImage) return;
    if (_selectedImages.length >= _maxImages) {
      showMessage(
        context,
        'En fazla $_maxImages fotoğraf ekleyebilirsiniz.',
        isError: true,
      );
      return;
    }
    setState(() => _isPickingImage = true);
    try {
      final photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      if (photo != null) {
        await _addPickedFiles([photo]);
      }
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Kamera açılamadı: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_isSubmitting || _isPickingImage) return;
    final remaining = _maxImages - _selectedImages.length;
    if (remaining <= 0) {
      showMessage(
        context,
        'En fazla $_maxImages fotoğraf ekleyebilirsiniz.',
        isError: true,
      );
      return;
    }
    setState(() => _isPickingImage = true);
    try {
      if (remaining == 1) {
        final photo = await _imagePicker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 80,
        );
        if (photo != null) {
          await _addPickedFiles([photo]);
        }
      } else {
        final photos = await _imagePicker.pickMultiImage(
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 80,
          limit: remaining,
        );
        if (photos.isNotEmpty) {
          await _addPickedFiles(photos);
        }
      }
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Galeri açılamadı: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting || _isPickingImage) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;

    if (user.siteId.trim().isEmpty) {
      showMessage(context, 'Hesabınıza bağlı site bilgisi eksik.', isError: true);
      return;
    }

    final isAdmin = appState.authRepository.isAdmin;
    if (!isAdmin && (user.apartmentId == null || user.apartmentId!.isEmpty)) {
      showMessage(
        context,
        'Hesabınıza atanmış bir daire bulunmadığı için arıza talebi oluşturamazsınız.',
        isError: true,
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitProgressText = _selectedImages.isNotEmpty
          ? 'Fotoğraflar yükleniyor (0/${_selectedImages.length})...'
          : 'Talep kaydediliyor...';
    });

    final imageUrls = <String>[];
    var firestoreSaved = false;
    try {
      final uploadGroupId = '${user.id}_${DateTime.now().millisecondsSinceEpoch}';
      for (var i = 0; i < _selectedImages.length; i++) {
        if (mounted) {
          setState(
            () => _submitProgressText =
                'Fotoğraflar yükleniyor (${i + 1}/${_selectedImages.length})...',
          );
        }
        final item = _selectedImages[i];
        final url = await _storageService.uploadMaintenanceImage(
          siteId: user.siteId,
          requestId: uploadGroupId,
          bytes: item.bytes,
          fileName: item.fileName,
          index: i + 1,
          uploadedBy: user.id,
        );
        imageUrls.add(url);
      }

      if (mounted) {
        setState(() => _submitProgressText = 'Talep kaydediliyor...');
      }

      final targetApartmentId = isAdmin
          ? (_selectedApartmentId == _commonAreaValue ? '' : _selectedApartmentId)
          : user.apartmentId!;

      final now = DateTime.now();
      final model = MaintenanceRequestModel(
        id: '',
        siteId: user.siteId,
        apartmentId: targetApartmentId,
        createdBy: user.id,
        title: _titleController.text.trim(),
        description: _descController.text.trim(),
        category: _category,
        priority: _priority,
        status: 'open',
        imageUrls: imageUrls,
        createdAt: now,
        updatedAt: now,
      );

      await appState.maintenanceRepository.createRequest(model);
      firestoreSaved = true;

      if (!isAdmin) {
        final senderSuffix =
            user.fullName.trim().isNotEmpty ? ' (${user.fullName.trim()})' : '';
        await appState.notificationRepository.notifyRoleSafe(
          siteId: user.siteId,
          targetRole: 'admin',
          title: model.priority == 'high'
              ? 'Acil Arıza Talebi'
              : 'Yeni Arıza Talebi',
          body: _clipText(
            '${model.title} • ${model.category} (${_priorityLabel(model.priority)})$senderSuffix',
          ),
          type: 'maintenance',
        );
      }

      if (mounted) {
        showMessage(context, 'Arıza talebiniz başarıyla oluşturuldu.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!firestoreSaved && imageUrls.isNotEmpty) {
        for (final url in imageUrls) {
          await _storageService.deleteByUrlSafe(url);
        }
      }
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitProgressText = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final isAdmin = appState.authRepository.isAdmin;
    final blockNames = <String, String>{
      for (final b in appState.adminRepository.blocks) b.id: b.name.trim(),
    };
    final apartments = _sortedApartments(
      appState.adminRepository.apartments,
      blockNames,
    );
    final isBusy = _isSubmitting || _isPickingImage;
    final canAddMore = _selectedImages.length < _maxImages;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTheme.desktopBreakpoint;

    final effectiveApartmentValue =
        apartments.any((a) => a.id == _selectedApartmentId)
            ? _selectedApartmentId
            : _commonAreaValue;

    return Scaffold(
      appBar: AppBar(title: const Text('Yeni Arıza Talebi')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(isDesktop ? 32 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isAdmin) ...[
                      KeyedSubtree(
                        key: ValueKey(
                          'apt_select_${apartments.length}_${blockNames.length}',
                        ),
                        child: DropdownButtonFormField<String>(
                          key: const Key('maintenance_apartment_dropdown'),
                          isExpanded: true,
                          initialValue: effectiveApartmentValue,
                          decoration: const InputDecoration(
                            labelText: 'İlgili Daire / Alan',
                            prefixIcon: Icon(Icons.door_front_door_outlined),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: _commonAreaValue,
                              child: Text(
                                'Ortak Alan / Genel',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...apartments.map((apt) {
                              final bName = blockNames[apt.blockId] ?? '';
                              final label = bName.isNotEmpty
                                  ? '$bName • Daire No: ${apt.doorNumber} (Kat ${apt.floor})'
                                  : 'Daire No: ${apt.doorNumber} (Kat ${apt.floor})';
                              return DropdownMenuItem(
                                value: apt.id,
                                child: Text(
                                  label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }),
                          ],
                          onChanged: _isSubmitting
                              ? null
                              : (val) {
                                  if (val != null) {
                                    setState(() => _selectedApartmentId = val);
                                  }
                                },
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      key: const Key('maintenance_title_field'),
                      controller: _titleController,
                      enabled: !_isSubmitting,
                      validator: (v) => Validators.requiredText(v, 'Başlık'),
                      decoration: const InputDecoration(
                        labelText: 'Arıza Başlığı',
                        hintText: 'Örn: Koridor aydınlatması yanmıyor',
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      key: const Key('maintenance_category_dropdown'),
                      isExpanded: true,
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: 'Kategori'),
                      items: _categories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text(c, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: _isSubmitting
                          ? null
                          : (val) {
                              if (val != null) setState(() => _category = val);
                            },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      key: const Key('maintenance_priority_dropdown'),
                      isExpanded: true,
                      initialValue: _priority,
                      decoration: const InputDecoration(labelText: 'Öncelik'),
                      items: const [
                        DropdownMenuItem(
                          value: 'low',
                          child: Text('Düşük', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 'medium',
                          child: Text('Orta', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 'high',
                          child: Text(
                            'Yüksek',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      onChanged: _isSubmitting
                          ? null
                          : (val) {
                              if (val != null) setState(() => _priority = val);
                            },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('maintenance_desc_field'),
                      controller: _descController,
                      enabled: !_isSubmitting,
                      maxLines: 4,
                      validator: (v) => Validators.requiredText(v, 'Açıklama'),
                      decoration: const InputDecoration(
                        labelText: 'Arıza Açıklaması',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Fotoğraflar (${_selectedImages.length}/$_maxImages) – İsteğe bağlı',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'JPG, PNG, WEBP veya HEIC • Fotoğraf başına en fazla 10 MB',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_supportsCamera)
                          OutlinedButton.icon(
                            key: const Key('pick_maintenance_camera_button'),
                            onPressed:
                                isBusy || !canAddMore ? null : _pickFromCamera,
                            icon: const Icon(
                              Icons.photo_camera_outlined,
                              size: 18,
                            ),
                            label: const Text('Kamera'),
                          ),
                        OutlinedButton.icon(
                          key: const Key('pick_maintenance_gallery_button'),
                          onPressed:
                              isBusy || !canAddMore ? null : _pickFromGallery,
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 18,
                          ),
                          label: const Text('Galeri'),
                        ),
                      ],
                    ),
                    if (_isPickingImage) ...[
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(),
                    ],
                    if (_selectedImages.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 140,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _selectedImages.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (context, idx) {
                            final img = _selectedImages[idx];
                            return SizedBox(
                              width: 160,
                              child: AttachmentPreviewCard(
                                bytes: img.bytes,
                                fileName: img.fileName,
                                fileSizeBytes: img.bytes.length,
                                forcePdf: false,
                                height: 140,
                                title: 'Fotoğraf ${idx + 1}',
                                onRemove: _isSubmitting
                                    ? null
                                    : () => setState(
                                          () => _selectedImages.removeAt(idx),
                                        ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('maintenance_submit_button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                      ),
                      onPressed: isBusy ? null : _submit,
                      child: _isSubmitting
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    _submitProgressText ?? 'Gönderiliyor...',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            )
                          : const Text('Talebi Gönder'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
