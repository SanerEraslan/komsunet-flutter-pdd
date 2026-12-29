// P-9.2 – Dosya/kamera seçicili ve önizlemeli ödeme bildirimi, yeniden gönderme ve admin onay ekranı
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/utils/date_formatter.dart';
import '../../core/utils/validators.dart';
import '../../models/apartment_model.dart';
import '../../models/dues_definition_model.dart';
import '../../models/extra_charge_model.dart';
import '../../models/payment_model.dart';
import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import '../../services/storage_service.dart';
import '../../widgets/attachment_preview.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/status_chip.dart';

class PaymentSubmitScreen extends StatefulWidget {
  final DuesDefinitionModel? dues;
  final PaymentModel? rejectedPayment;

  const PaymentSubmitScreen({
    super.key,
    this.dues,
    this.rejectedPayment,
  });

  @override
  State<PaymentSubmitScreen> createState() => _PaymentSubmitScreenState();
}

class _PaymentSubmitScreenState extends State<PaymentSubmitScreen> {
  static const _allowedReceiptExtensions = [
    'pdf',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
  ];

  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _storageService = StorageService();
  final _imagePicker = ImagePicker();

  Uint8List? _selectedReceiptBytes;
  String? _selectedReceiptName;
  int? _selectedReceiptSize;

  final Set<String> _reviewingPaymentIds = {};
  bool _keepPreviousReceipt = true;
  bool _didPrefillAmount = false;
  bool _isPickingFile = false;
  bool _isSubmitting = false;

  bool get _isResubmit => widget.rejectedPayment != null;

  bool get _supportsCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    if (_isResubmit) {
      _amountController.text = widget.rejectedPayment!.amount
          .toStringAsFixed(2)
          .replaceAll('.', ',');
      _didPrefillAmount = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didPrefillAmount || widget.dues == null) return;
    _didPrefillAmount = true;

    final appState = AppScope.read(context);
    final apartmentId = appState.authRepository.currentUser?.apartmentId;
    final defaultAmount = (apartmentId != null && apartmentId.isNotEmpty)
        ? appState.financeRepository.remainingForDues(widget.dues!, apartmentId)
        : widget.dues!.amount;
    final amountToShow =
        defaultAmount > 0 ? defaultAmount : widget.dues!.amount;
    _amountController.text = amountToShow.toStringAsFixed(2).replaceAll('.', ',');
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  Future<void> _reloadAdminData() async {
    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;
    if (user == null || user.siteId.isEmpty || !authRepo.isAdmin) return;
    try {
      await Future.wait([
        appState.financeRepository.loadAll(user.siteId),
        appState.adminRepository.loadApartments(user.siteId),
        appState.adminRepository.loadUsers(user.siteId),
      ]);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Veriler yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    }
  }

  void _setSelectedReceipt({
    required Uint8List bytes,
    required String fileName,
    int? fileSize,
  }) {
    if (!mounted) return;
    if (bytes.isEmpty) {
      showMessage(context, 'Seçilen dosya boş görünüyor.', isError: true);
      return;
    }
    if (bytes.length > StorageService.maxFileSizeBytes) {
      showMessage(
        context,
        'Dosya boyutu en fazla 10 MB olabilir (${formatFileSize(bytes.length)}).',
        isError: true,
      );
      return;
    }
    setState(() {
      _selectedReceiptBytes = bytes;
      _selectedReceiptName = fileName;
      _selectedReceiptSize = fileSize ?? bytes.length;
    });
  }

  void _clearSelectedReceipt() {
    setState(() {
      _selectedReceiptBytes = null;
      _selectedReceiptName = null;
      _selectedReceiptSize = null;
    });
  }

  Future<void> _pickReceiptFromImage(ImageSource source) async {
    if (_isSubmitting || _isPickingFile) return;
    setState(() => _isPickingFile = true);
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      _setSelectedReceipt(
        bytes: bytes,
        fileName: picked.name.isNotEmpty ? picked.name : 'dekont.jpg',
        fileSize: bytes.length,
      );
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Görsel seçilemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingFile = false);
    }
  }

  Future<void> _pickReceiptFromFile() async {
    if (_isSubmitting || _isPickingFile) return;
    setState(() => _isPickingFile = true);
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _allowedReceiptExtensions,
      );
      if (picked == null) return;

      final ext = (picked.extension ?? '').toLowerCase();
      if (ext.isNotEmpty && !_allowedReceiptExtensions.contains(ext)) {
        if (mounted) {
          showMessage(
            context,
            'Desteklenmeyen dosya türü (.$ext). JPG, PNG, WEBP, HEIC veya PDF seçiniz.',
            isError: true,
          );
        }
        return;
      }

      final knownSize = picked.lengthSync() ?? await picked.length();
      if (knownSize != null && knownSize > StorageService.maxFileSizeBytes) {
        if (mounted) {
          showMessage(
            context,
            'Seçilen dosya 10 MB sınırını aşıyor (${formatFileSize(knownSize)}).',
            isError: true,
          );
        }
        return;
      }

      final bytes = await picked.readAsBytes();
      _setSelectedReceipt(
        bytes: bytes,
        fileName: picked.name,
        fileSize: knownSize ?? bytes.length,
      );
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Dosya seçilemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingFile = false);
    }
  }

  Future<void> _submitPayment() async {
    if (_isSubmitting || _isPickingFile) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    final dues = widget.dues;

    if (user == null ||
        user.apartmentId == null ||
        user.apartmentId!.isEmpty ||
        dues == null) {
      showMessage(context, 'Daire veya aidat bilgisi eksik.', isError: true);
      return;
    }

    if (!_isResubmit &&
        appState.financeRepository.hasPendingPaymentForDues(
          dues.id,
          apartmentId: user.apartmentId,
        )) {
      showMessage(
        context,
        'Bu aidat için zaten onay bekleyen bir ödeme bildiriminiz var.',
        isError: true,
      );
      return;
    }

    if (!_isResubmit &&
        appState.financeRepository.remainingForDues(dues, user.apartmentId!) <=
            0) {
      showMessage(
        context,
        'Bu aidat borcu tamamen ödenmiş görünüyor.',
        isError: true,
      );
      return;
    }

    final amount = Validators.parseAmount(_amountController.text) ?? 0.0;
    if (!amount.isFinite || amount <= 0) {
      showMessage(context, 'Geçerli bir ödeme tutarı giriniz.', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);
    String? uploadedReceiptUrl;
    var firestoreSaved = false;
    try {
      if (_selectedReceiptBytes != null && _selectedReceiptName != null) {
        uploadedReceiptUrl = await _storageService.uploadPaymentReceipt(
          siteId: user.siteId,
          paymentId:
              '${user.id}_${dues.id}_${DateTime.now().millisecondsSinceEpoch}',
          bytes: _selectedReceiptBytes!,
          fileName: _selectedReceiptName!,
          uploadedBy: user.id,
        );
      }

      if (_isResubmit) {
        final receiptParam =
            uploadedReceiptUrl ?? (_keepPreviousReceipt ? null : '');
        await appState.financeRepository.resubmitPayment(
          rejectedPayment: widget.rejectedPayment!,
          userId: user.id,
          amount: amount,
          receiptUrl: receiptParam,
        );
      } else {
        final payment = PaymentModel(
          id: '',
          siteId: user.siteId,
          duesId: dues.id,
          apartmentId: user.apartmentId!,
          userId: user.id,
          amount: amount,
          receiptUrl: uploadedReceiptUrl,
          status: 'pending',
          paidAt: DateTime.now(),
        );
        await appState.financeRepository.submitPayment(payment);
      }
      firestoreSaved = true;

      final senderSuffix =
          user.fullName.trim().isNotEmpty ? ' (${user.fullName.trim()})' : '';
      await appState.notificationRepository.notifyRoleSafe(
        siteId: user.siteId,
        targetRole: 'admin',
        title: _isResubmit ? 'Yeniden Ödeme Bildirimi' : 'Yeni Ödeme Bildirimi',
        body:
            '${dues.title} için ${DateFormatter.formatCurrency(amount)} tutarında$senderSuffix ödeme bildirimi gönderildi.',
        type: 'payment',
      );

      if (mounted) {
        showMessage(
          context,
          _isResubmit
              ? 'Ödeme bildiriminiz yeniden yönetici onayına gönderildi.'
              : 'Ödeme bildiriminiz yönetici onayına gönderildi.',
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!firestoreSaved && uploadedReceiptUrl != null) {
        await _storageService.deleteByUrlSafe(uploadedReceiptUrl);
      }
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _reviewPayment(PaymentModel payment, String status) async {
    if (_reviewingPaymentIds.contains(payment.id)) return;

    final isApprove = status == 'approved';
    final note = await showDialog<String?>(
      context: context,
      builder: (_) => _ReviewPaymentDialog(isApprove: isApprove),
    );
    if (note == null || !mounted) return;

    setState(() => _reviewingPaymentIds.add(payment.id));
    final appState = AppScope.read(context);
    final reviewerId = appState.authRepository.currentUser?.id ?? '';
    final trimmedNote = note.trim();
    try {
      await appState.financeRepository.reviewPayment(
        paymentId: payment.id,
        status: status,
        reviewerId: reviewerId,
        adminNote: trimmedNote.isEmpty ? null : trimmedNote,
      );
      await appState.notificationRepository.notifyUserSafe(
        siteId: payment.siteId,
        userId: payment.userId,
        title: isApprove ? 'Ödemeniz Onaylandı' : 'Ödemeniz Reddedildi',
        body: isApprove
            ? '${DateFormatter.formatCurrency(payment.amount)} tutarındaki ödeme bildiriminiz onaylandı.'
            : '${DateFormatter.formatCurrency(payment.amount)} tutarındaki ödeme bildiriminiz reddedildi.'
                '${trimmedNote.isNotEmpty ? ' Neden: $trimmedNote' : ''}',
        type: 'payment',
      );
      if (mounted) {
        showMessage(
          context,
          isApprove ? 'Ödeme onaylandı.' : 'Ödeme reddedildi.',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) {
        setState(() => _reviewingPaymentIds.remove(payment.id));
      }
    }
  }

  ApartmentModel? _findApartment(
    List<ApartmentModel> apartments,
    String apartmentId,
  ) {
    for (final apt in apartments) {
      if (apt.id == apartmentId) return apt;
    }
    return null;
  }

  ExtraChargeModel? _findExtraCharge(
    List<ExtraChargeModel> list,
    String chargeId,
  ) {
    for (final c in list) {
      if (c.id == chargeId) return c;
    }
    return null;
  }

  DuesDefinitionModel? _findDues(
    List<DuesDefinitionModel> duesList,
    String duesId,
  ) {
    for (final d in duesList) {
      if (d.id == duesId) return d;
    }
    return null;
  }

  UserModel? _findUser(List<UserModel> users, String userId) {
    for (final u in users) {
      if (u.id == userId) return u;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = AppScope.of(context).authRepository.isAdmin;
    if (isAdmin) {
      return _buildAdminScaffold(context);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_isResubmit ? 'Tekrar Ödeme Bildir' : 'Ödeme Bildirimi'),
      ),
      body: _buildResidentForm(context),
    );
  }

  Widget _buildAdminScaffold(BuildContext context) {
    final payments = AppScope.of(context).financeRepository.payments;
    final pending = payments.where((p) => p.isPending).toList()
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    final approved = payments.where((p) => p.isApproved).toList()
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    final rejected = payments.where((p) => p.isRejected).toList()
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ödeme Onayları'),
          actions: [
            IconButton(
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh),
              onPressed: _reloadAdminData,
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: 'Bekleyen (${pending.length})'),
              Tab(text: 'Onaylı (${approved.length})'),
              Tab(text: 'Red (${rejected.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildAdminList(
              context,
              pending,
              emptyMessage: 'Onay bekleyen ödeme bildirimi bulunmuyor.',
              isPendingTab: true,
            ),
            _buildAdminList(
              context,
              approved,
              emptyMessage: 'Henüz onaylanmış ödeme bulunmuyor.',
              isPendingTab: false,
            ),
            _buildAdminList(
              context,
              rejected,
              emptyMessage: 'Reddedilmiş ödeme bulunmuyor.',
              isPendingTab: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdminList(
    BuildContext context,
    List<PaymentModel> list, {
    required String emptyMessage,
    required bool isPendingTab,
  }) {
    if (list.isEmpty) {
      return EmptyState(
        icon: isPendingTab
            ? Icons.check_circle_outline
            : Icons.receipt_long_outlined,
        message: emptyMessage,
      );
    }

    final appState = AppScope.of(context);
    final apartments = appState.adminRepository.apartments;
    final duesList = appState.financeRepository.dues;
    final users = appState.adminRepository.users;
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final extraChargesList = AppScope.of(context).financeRepository.extraCharges;

    return RefreshIndicator(
      onRefresh: _reloadAdminData,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final payment = list[index];
          final apartment = _findApartment(apartments, payment.apartmentId);
          final dues = _findDues(duesList, payment.duesId);
          final extraCharge = payment.isExtraCharge && payment.extraChargeId != null ? _findExtraCharge(extraChargesList, payment.extraChargeId!) : null;
          final payer = _findUser(users, payment.userId);
          final isReviewing = _reviewingPaymentIds.contains(payment.id);
          final hasReceipt =
              payment.receiptUrl != null && payment.receiptUrl!.trim().isNotEmpty;

          final String statusLabel;
          final Color statusColor;
          if (payment.isApproved) {
            statusLabel = 'Onaylandı';
            statusColor = Colors.green;
          } else if (payment.isRejected) {
            statusLabel = 'Reddedildi';
            statusColor = Colors.red;
          } else {
            statusLabel = 'Beklemede';
            statusColor = Colors.orange;
          }

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          DateFormatter.formatCurrency(payment.amount),
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusChip(label: statusLabel, color: statusColor),
                    ],
                  ),
                  if (payment.previousPaymentId != null) ...[
                    const SizedBox(height: 6),
                    const StatusChip(
                      label: 'Yeniden Bildirim',
                      color: Colors.indigo,
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (payment.isExtraCharge) ...[
                    const StatusChip(
                      label: 'Ek Ödeme / Arıza',
                      color: Colors.deepPurple,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      extraCharge != null
                          ? 'Ek Ödeme: ${extraCharge.title} (${extraCharge.categoryDisplayName})'
                          : 'Ek Ödeme İstemi',
                    ),
                  ] else if (dues != null)
                    Text('Aidat: ${dues.title}'),
                  Text(
                    apartment != null
                        ? 'Daire: No ${apartment.doorNumber} • Kat ${apartment.floor}'
                        : 'Daire bilgisi bulunamadı',
                  ),
                  if (payer != null && payer.fullName.isNotEmpty)
                    Text('Gönderen: ${payer.fullName}'),
                  Text('Tarih: ${DateFormatter.formatDateTime(payment.paidAt)}'),
                  if (hasReceipt) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Ödeme Dekontu',
                      style: textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AttachmentPreviewCard(
                      url: payment.receiptUrl,
                      height: 160,
                      title: 'Ödeme Dekontu',
                    ),
                  ] else ...[
                    const SizedBox(height: 6),
                    Text(
                      'Dekont eklenmedi.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (payment.adminNote != null &&
                      payment.adminNote!.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Not: ${payment.adminNote!.trim()}',
                      style: textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (isPendingTab) ...[
                    const Divider(height: 20),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: Key('reject_payment_${payment.id}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            foregroundColor: colorScheme.error,
                            side: BorderSide(color: colorScheme.error),
                          ),
                          onPressed: isReviewing
                              ? null
                              : () => _reviewPayment(payment, 'rejected'),
                          icon: const Icon(Icons.close, size: 18),
                          label: const Text('Reddet'),
                        ),
                        FilledButton.icon(
                          key: Key('approve_payment_${payment.id}'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          onPressed: isReviewing
                              ? null
                              : () => _reviewPayment(payment, 'approved'),
                          icon: isReviewing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check, size: 18),
                          label: const Text('Onayla'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildResidentForm(BuildContext context) {
    if (widget.dues == null) {
      return const EmptyState(
        icon: Icons.receipt_outlined,
        message: 'Ödeme yapmak için aidat listesinden bir dönem seçiniz.',
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final rejected = widget.rejectedPayment;
    final hasPreviousReceipt =
        rejected?.receiptUrl != null && rejected!.receiptUrl!.trim().isNotEmpty;
    final isBusy = _isSubmitting || _isPickingFile;
    final hasNewReceipt = _selectedReceiptBytes != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.dues!.title,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Aidat Tutarı: ${DateFormatter.formatCurrency(widget.dues!.amount)}',
                    ),
                    Text(
                      'Son Ödeme: ${DateFormatter.formatDate(widget.dues!.dueDate)}',
                    ),
                  ],
                ),
              ),
            ),
            if (rejected != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reddedilen Önceki Bildirim',
                      style: textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${DateFormatter.formatCurrency(rejected.amount)} • ${DateFormatter.formatDateTime(rejected.paidAt)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onErrorContainer,
                      ),
                    ),
                    if (rejected.adminNote != null &&
                        rejected.adminNote!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Red Nedeni: ${rejected.adminNote!.trim()}',
                        style: textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            TextFormField(
              key: const Key('payment_amount_field'),
              controller: _amountController,
              enabled: !_isSubmitting,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: Validators.amount,
              decoration: const InputDecoration(
                labelText: 'Ödenen Tutar (₺)',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              hasPreviousReceipt
                  ? 'Yeni Dekont (İsteğe bağlı)'
                  : 'Dekont (İsteğe bağlı)',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'JPG, PNG, WEBP, HEIC veya PDF • En fazla 10 MB',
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
                    key: const Key('pick_receipt_camera_button'),
                    onPressed: isBusy
                        ? null
                        : () => _pickReceiptFromImage(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Kamera'),
                  ),
                OutlinedButton.icon(
                  key: const Key('pick_receipt_gallery_button'),
                  onPressed: isBusy
                      ? null
                      : () => _pickReceiptFromImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Galeri'),
                ),
                OutlinedButton.icon(
                  key: const Key('pick_receipt_file_button'),
                  onPressed: isBusy ? null : _pickReceiptFromFile,
                  icon: const Icon(Icons.attach_file_rounded, size: 18),
                  label: const Text('PDF / Dosya'),
                ),
              ],
            ),
            if (_isPickingFile) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            if (hasNewReceipt) ...[
              const SizedBox(height: 12),
              AttachmentPreviewCard(
                bytes: _selectedReceiptBytes,
                fileName: _selectedReceiptName,
                fileSizeBytes: _selectedReceiptSize,
                title: _selectedReceiptName ?? 'Seçilen Dekont',
                height: 180,
                onRemove: _isSubmitting ? null : _clearSelectedReceipt,
              ),
            ],
            if (hasPreviousReceipt && !hasNewReceipt) ...[
              const SizedBox(height: 14),
              Text(
                'Önceki Dekont Önizlemesi',
                style: textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              AttachmentPreviewCard(
                url: rejected.receiptUrl,
                height: 150,
                title: 'Önceki Dekont',
              ),
              const SizedBox(height: 4),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _keepPreviousReceipt,
                onChanged: _isSubmitting
                    ? null
                    : (val) =>
                        setState(() => _keepPreviousReceipt = val ?? true),
                title: const Text('Yeni dosya seçmezsem önceki dekontu koru'),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('submit_payment_button'),
              onPressed: isBusy ? null : _submitPayment,
              child: _isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _isResubmit
                          ? 'Tekrar Onaya Gönder'
                          : 'Ödeme Bildirimi Gönder',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewPaymentDialog extends StatefulWidget {
  final bool isApprove;

  const _ReviewPaymentDialog({required this.isApprove});

  @override
  State<_ReviewPaymentDialog> createState() => _ReviewPaymentDialogState();
}

class _ReviewPaymentDialogState extends State<_ReviewPaymentDialog> {
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isApprove ? 'Ödemeyi Onayla' : 'Ödemeyi Reddet'),
      content: TextField(
        key: const Key('payment_review_note_field'),
        controller: _noteController,
        maxLines: 2,
        decoration: InputDecoration(
          labelText: widget.isApprove
              ? 'Açıklama Notu (İsteğe bağlı)'
              : 'Red Nedeni (İsteğe bağlı)',
          hintText: widget.isApprove
              ? null
              : 'Örn: Dekont okunaksız veya tutar eksik.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('İptal'),
        ),
        FilledButton(
          key: const Key('payment_review_confirm_button'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 40),
            backgroundColor: widget.isApprove
                ? null
                : Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.of(context).pop(_noteController.text),
          child: Text(widget.isApprove ? 'Onayla' : 'Reddet'),
        ),
      ],
    );
  }
}