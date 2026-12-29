// P-11.4 – Ortak alan rezervasyon (çalışma saati, geçmiş saat, günün doluluğu, kapasite, onay ve bildirim)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_formatter.dart';
import '../../models/apartment_model.dart';
import '../../models/facility_model.dart';
import '../../models/reservation_model.dart';
import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';

class ReservationsScreen extends StatefulWidget {
  const ReservationsScreen({super.key});

  @override
  State<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends State<ReservationsScreen> {
  String? _selectedFacilityId;
  late DateTime _selectedDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  final _guestCountController = TextEditingController(text: '1');
  final Set<String> _processingReservationIds = {};
  bool _isSubmitting = false;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _setDefaultDateAndTime();
  }

  @override
  void dispose() {
    _guestCountController.dispose();
    super.dispose();
  }

  void _setDefaultDateAndTime() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (now.hour < 9) {
      _selectedDate = today;
      _startTime = const TimeOfDay(hour: 10, minute: 0);
      _endTime = const TimeOfDay(hour: 11, minute: 0);
    } else if (now.hour < 21) {
      _selectedDate = today;
      _startTime = TimeOfDay(hour: now.hour + 1, minute: 0);
      _endTime = TimeOfDay(hour: now.hour + 2, minute: 0);
    } else {
      _selectedDate = today.add(const Duration(days: 1));
      _startTime = const TimeOfDay(hour: 10, minute: 0);
      _endTime = const TimeOfDay(hour: 11, minute: 0);
    }
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  String _clipText(String text, {int maxLength = 900}) {
    final trimmed = text.trim();
    if (trimmed.length <= maxLength) return trimmed;
    return '${trimmed.substring(0, maxLength - 1)}…';
  }

  String _formatHourMinute(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  int? _parseMinutesOfDay(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    if (h == 24 && m == 0) return 24 * 60;
    if (h < 0 || h > 23 || m < 0 || m > 59) return null;
    return h * 60 + m;
  }

  bool _isWithinOperatingHours(
    FacilityModel facility,
    TimeOfDay start,
    TimeOfDay end,
  ) {
    final openMin = _parseMinutesOfDay(facility.openTime);
    final rawCloseMin = _parseMinutesOfDay(facility.closeTime);
    if (openMin == null || rawCloseMin == null) return true;
    final closeMin = (rawCloseMin == 0 && openMin > 0) ? 24 * 60 : rawCloseMin;
    if (closeMin == openMin) return true; // 24 saat açık kabul et
    if (closeMin < openMin) return true; // Gece yarısını aşan tesis
    final startMin = start.hour * 60 + start.minute;
    final endMin = end.hour * 60 + end.minute;
    return startMin >= openMin && endMin <= closeMin;
  }

  FacilityModel? _effectiveFacility(List<FacilityModel> activeFacilities) {
    if (activeFacilities.isEmpty) return null;
    if (_selectedFacilityId != null) {
      for (final f in activeFacilities) {
        if (f.id == _selectedFacilityId) return f;
      }
    }
    return activeFacilities.first;
  }

  FacilityModel? _findAnyFacility(
    List<FacilityModel> facilities,
    String facilityId,
  ) {
    for (final f in facilities) {
      if (f.id == facilityId) return f;
    }
    return null;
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

  UserModel? _findUser(List<UserModel> users, String userId) {
    for (final u in users) {
      if (u.id == userId) return u;
    }
    return null;
  }

  List<ReservationModel> _getDayReservations(
    List<ReservationModel> allReservations,
    String facilityId,
    DateTime date,
  ) {
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final result = allReservations.where((r) {
      if (r.facilityId != facilityId) return false;
      if (r.status != 'confirmed' && r.status != 'pending') return false;
      return r.startTime.isBefore(dayEnd) && r.endTime.isAfter(dayStart);
    }).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return result;
  }

  DateTime _buildStart() => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _startTime.hour,
        _startTime.minute,
      );

  DateTime _buildEnd() => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _endTime.hour,
        _endTime.minute,
      );

  int get _parsedGuestCount =>
      int.tryParse(_guestCountController.text.trim()) ?? 0;

  void _setGuestCountText(int value) {
    final text = '$value';
    _guestCountController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _stepGuestCount(int delta, int maxCapacity) {
    final current = _parsedGuestCount;
    final next = (current + delta).clamp(1, maxCapacity > 0 ? maxCapacity : 1);
    setState(() => _setGuestCountText(next));
  }

  void _onFacilityChanged(
    String? facilityId,
    List<FacilityModel> activeFacilities,
  ) {
    if (facilityId == null) return;
    final nextFacility = _findAnyFacility(activeFacilities, facilityId);
    setState(() {
      _selectedFacilityId = facilityId;
      if (nextFacility != null && _parsedGuestCount > nextFacility.maxCapacity) {
        _setGuestCountText(
          nextFacility.maxCapacity > 0 ? nextFacility.maxCapacity : 1,
        );
      }
    });
  }

  Future<void> _pickDate() async {
    if (_isSubmitting) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lastDate = today.add(const Duration(days: 90));
    final selectedDay = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    final initialDate = selectedDay.isBefore(today)
        ? today
        : (selectedDay.isAfter(lastDate) ? lastDate : selectedDay);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: lastDate,
    );
    if (picked != null && mounted) {
      setState(
        () => _selectedDate = DateTime(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _pickStartTime() async {
    if (_isSubmitting) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (picked != null && mounted) {
      setState(() => _startTime = picked);
    }
  }

  Future<void> _pickEndTime() async {
    if (_isSubmitting) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );
    if (picked != null && mounted) {
      setState(() => _endTime = picked);
    }
  }

  Future<void> _reload() async {
    if (_isRefreshing) return;
    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;
    if (user == null || user.siteId.trim().isEmpty) return;

    final hasApartment =
        user.apartmentId != null && user.apartmentId!.trim().isNotEmpty;

    setState(() => _isRefreshing = true);
    try {
      await Future.wait([
        appState.communityRepository.loadAll(
          user.siteId,
          userId: user.id,
          roleId: user.roleId,
          apartmentId: user.apartmentId,
        ),
        if (authRepo.isResident && hasApartment)
          appState.adminRepository.loadApartmentById(user.apartmentId!.trim())
        else if (!authRepo.isResident)
          appState.adminRepository.loadApartments(user.siteId),
        if (authRepo.isAdmin) appState.adminRepository.loadUsers(user.siteId),
      ]);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Rezervasyonlar yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _createReservation(
    List<FacilityModel> activeFacilities, {
    TabController? tabController,
    int? targetTabIndex,
  }) async {
    if (_isSubmitting) return;
    final facility = _effectiveFacility(activeFacilities);
    if (facility == null) {
      showMessage(context, 'Lütfen bir ortak alan seçiniz.', isError: true);
      return;
    }

    final start = _buildStart();
    final end = _buildEnd();
    if (!end.isAfter(start)) {
      showMessage(
        context,
        'Bitiş saati başlangıç saatinden sonra olmalıdır.',
        isError: true,
      );
      return;
    }
    if (start.isBefore(DateTime.now())) {
      showMessage(
        context,
        'Geçmiş tarih veya saat için rezervasyon oluşturulamaz.',
        isError: true,
      );
      return;
    }
    if (!_isWithinOperatingHours(facility, _startTime, _endTime)) {
      showMessage(
        context,
        'Seçilen saatler tesisin çalışma saatleri (${facility.openTime}-${facility.closeTime}) dışında.',
        isError: true,
      );
      return;
    }

    final guests = _parsedGuestCount;
    if (guests < 1) {
      showMessage(context, 'Kişi sayısı en az 1 olmalıdır.', isError: true);
      return;
    }
    if (guests > facility.maxCapacity) {
      showMessage(
        context,
        'Kişi sayısı tesisin maksimum kapasitesini (${facility.maxCapacity} kişi) aşamaz.',
        isError: true,
      );
      return;
    }

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;

    final isAdmin = appState.authRepository.isAdmin;
    if (!isAdmin && (user.apartmentId == null || user.apartmentId!.isEmpty)) {
      showMessage(
        context,
        'Hesabınıza atanmış bir daire bulunmuyor. Yöneticiyle iletişime geçiniz.',
        isError: true,
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final reservation = ReservationModel(
        id: '',
        siteId: user.siteId,
        facilityId: facility.id,
        userId: user.id,
        apartmentId: user.apartmentId ?? '',
        startTime: start,
        endTime: end,
        guestCount: guests,
        status: isAdmin ? 'confirmed' : 'pending',
        createdAt: DateTime.now(),
      );
      await appState.communityRepository.createReservation(
        reservation,
        isAdmin: isAdmin,
      );
      if (!isAdmin) {
        final senderSuffix =
            user.fullName.trim().isNotEmpty ? ' (${user.fullName.trim()})' : '';
        await appState.notificationRepository.notifyRoleSafe(
          siteId: user.siteId,
          targetRole: 'admin',
          title: 'Yeni Rezervasyon Talebi',
          body: _clipText(
            '${facility.name} • ${DateFormatter.formatDate(start)} '
            '${_formatHourMinute(start)}-${_formatHourMinute(end)} ($guests kişi)$senderSuffix onay bekliyor.',
          ),
          type: 'reservation',
        );
      }
      if (mounted) {
        setState(() {
          _setGuestCountText(1);
          _setDefaultDateAndTime();
        });
        showMessage(
          context,
          isAdmin
              ? 'Rezervasyon oluşturuldu ve onaylandı.'
              : 'Rezervasyon talebiniz yönetici onayına gönderildi.',
        );
        if (tabController != null && targetTabIndex != null) {
          tabController.animateTo(targetTabIndex);
        }
      }
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _approveReservation(ReservationModel res) async {
    if (_processingReservationIds.contains(res.id)) return;
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;

    setState(() => _processingReservationIds.add(res.id));
    try {
      await appState.communityRepository.reviewReservation(
        reservationId: res.id,
        status: 'confirmed',
        reviewerId: user.id,
      );
      final facilityName = _findAnyFacility(
            appState.communityRepository.facilities,
            res.facilityId,
          )?.name ??
          'Ortak Alan';
      await appState.notificationRepository.notifyUserSafe(
        siteId: res.siteId,
        userId: res.userId,
        title: 'Rezervasyonunuz Onaylandı',
        body: _clipText(
          '$facilityName • ${DateFormatter.formatDate(res.startTime)} '
          '${_formatHourMinute(res.startTime)}-${_formatHourMinute(res.endTime)} (${res.guestCount} kişi) rezervasyonunuz onaylandı.',
        ),
        type: 'reservation',
      );
      if (mounted) showMessage(context, 'Rezervasyon onaylandı.');
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) {
        setState(() => _processingReservationIds.remove(res.id));
      }
    }
  }

  Future<void> _rejectReservation(ReservationModel res) async {
    if (_processingReservationIds.contains(res.id)) return;
    final note = await showDialog<String?>(
      context: context,
      builder: (_) => const _RejectReservationDialog(),
    );
    if (note == null || !mounted) return;

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;

    final trimmedNote = note.trim();
    setState(() => _processingReservationIds.add(res.id));
    try {
      await appState.communityRepository.reviewReservation(
        reservationId: res.id,
        status: 'rejected',
        reviewerId: user.id,
        adminNote: trimmedNote,
      );
      final facilityName = _findAnyFacility(
            appState.communityRepository.facilities,
            res.facilityId,
          )?.name ??
          'Ortak Alan';
      await appState.notificationRepository.notifyUserSafe(
        siteId: res.siteId,
        userId: res.userId,
        title: 'Rezervasyonunuz Reddedildi',
        body: _clipText(
          '$facilityName • ${DateFormatter.formatDate(res.startTime)} '
          '${_formatHourMinute(res.startTime)}-${_formatHourMinute(res.endTime)} talebiniz reddedildi.'
          '${trimmedNote.isNotEmpty ? ' Neden: $trimmedNote' : ''}',
        ),
        type: 'reservation',
      );
      if (mounted) showMessage(context, 'Rezervasyon reddedildi.');
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) {
        setState(() => _processingReservationIds.remove(res.id));
      }
    }
  }

  Future<void> _cancelReservation(ReservationModel res) async {
    if (_processingReservationIds.contains(res.id)) return;
    final appState = AppScope.read(context);
    final facilityName = _findAnyFacility(
          appState.communityRepository.facilities,
          res.facilityId,
        )?.name ??
        'Ortak Alan';

    final confirmed = await showConfirmDialog(
      context,
      title: 'Rezervasyon İptali',
      message:
          '$facilityName • ${DateFormatter.formatDate(res.startTime)} '
          '${_formatHourMinute(res.startTime)}-${_formatHourMinute(res.endTime)} rezervasyonunu iptal etmek istediğinize emin misiniz?',
      confirmText: 'İptal Et',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    final user = appState.authRepository.currentUser;
    final isAdmin = appState.authRepository.isAdmin;

    setState(() => _processingReservationIds.add(res.id));
    try {
      await appState.communityRepository.cancelReservation(res.id);

      if (!isAdmin && user != null) {
        final senderSuffix =
            user.fullName.trim().isNotEmpty ? ' (${user.fullName.trim()})' : '';
        await appState.notificationRepository.notifyRoleSafe(
          siteId: res.siteId,
          targetRole: 'admin',
          title: 'Rezervasyon İptal Edildi',
          body: _clipText(
            '$facilityName • ${DateFormatter.formatDate(res.startTime)} '
            '${_formatHourMinute(res.startTime)}-${_formatHourMinute(res.endTime)} (${res.guestCount} kişi)$senderSuffix iptal edildi.',
          ),
          type: 'reservation',
        );
      } else if (isAdmin &&
          user != null &&
          res.userId.isNotEmpty &&
          res.userId != user.id) {
        await appState.notificationRepository.notifyUserSafe(
          siteId: res.siteId,
          userId: res.userId,
          title: 'Rezervasyonunuz İptal Edildi',
          body: _clipText(
            '$facilityName • ${DateFormatter.formatDate(res.startTime)} '
            '${_formatHourMinute(res.startTime)}-${_formatHourMinute(res.endTime)} rezervasyonunuz site yönetimi tarafından iptal edildi.',
          ),
          type: 'reservation',
        );
      }

      if (mounted) showMessage(context, 'Rezervasyon iptal edildi.');
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) {
        setState(() => _processingReservationIds.remove(res.id));
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'confirmed':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'cancelled':
        return Colors.grey;
      default:
        return Colors.orange;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'confirmed':
        return 'Onaylandı';
      case 'rejected':
        return 'Reddedildi';
      case 'cancelled':
        return 'İptal Edildi';
      default:
        return 'Onay Bekliyor';
    }
  }

  Widget _buildRefreshButton() {
    return IconButton(
      tooltip: 'Yenile',
      icon: _isRefreshing
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.refresh),
      onPressed: _isRefreshing ? null : _reload,
    );
  }

  Widget _buildRefreshableEmpty({
    required IconData icon,
    required String message,
  }) {
    return RefreshIndicator(
      onRefresh: _reload,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: EmptyState(icon: icon, message: message),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final communityRepo = appState.communityRepository;
    final isAdmin = appState.authRepository.isAdmin;
    final user = appState.authRepository.currentUser;
    final allFacilities = communityRepo.facilities;
    final activeFacilities = allFacilities.where((f) => f.isActive).toList();
    final allReservations = communityRepo.reservations;

    final pendingList = allReservations
        .where((r) => r.status == 'pending')
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

    final allSorted = List<ReservationModel>.from(allReservations)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final myReservations = allReservations
        .where(
          (r) =>
              r.userId == user?.id ||
              (user?.apartmentId != null &&
                  user!.apartmentId!.isNotEmpty &&
                  r.apartmentId == user.apartmentId),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final isInitialLoading = communityRepo.isLoading &&
        allFacilities.isEmpty &&
        allReservations.isEmpty;
    final hasBlockingError = communityRepo.error != null &&
        allFacilities.isEmpty &&
        allReservations.isEmpty;

    if (isAdmin) {
      return DefaultTabController(
        length: 3,
        child: Builder(
          builder: (tabContext) => Scaffold(
            appBar: AppBar(
              title: const Text('Ortak Alan Rezervasyon'),
              actions: [_buildRefreshButton()],
              bottom: TabBar(
                tabs: [
                  Tab(text: 'Onay Bekleyen (${pendingList.length})'),
                  Tab(text: 'Tümü (${allSorted.length})'),
                  const Tab(text: 'Yeni'),
                ],
              ),
            ),
            body: isInitialLoading
                ? const LoadingView(message: 'Rezervasyonlar yükleniyor...')
                : hasBlockingError
                    ? ErrorView(
                        message: communityRepo.error!,
                        onRetry: _reload,
                      )
                    : TabBarView(
                        children: [
                          _buildReservationList(
                            context,
                            pendingList,
                            allFacilities,
                            isAdmin: true,
                            emptyMessage:
                                'Onay bekleyen rezervasyon talebi bulunmuyor.',
                          ),
                          _buildReservationList(
                            context,
                            allSorted,
                            allFacilities,
                            isAdmin: true,
                            emptyMessage: 'Henüz rezervasyon bulunmuyor.',
                          ),
                          _buildCreateFormTab(
                            tabContext,
                            activeFacilities,
                            allReservations,
                            isAdmin: true,
                            targetTabAfterSubmit: 1,
                          ),
                        ],
                      ),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (tabContext) => Scaffold(
          appBar: AppBar(
            title: const Text('Ortak Alan Rezervasyon'),
            actions: [_buildRefreshButton()],
            bottom: TabBar(
              tabs: [
                const Tab(text: 'Yeni Rezervasyon'),
                Tab(text: 'Taleplerim (${myReservations.length})'),
              ],
            ),
          ),
          body: isInitialLoading
              ? const LoadingView(message: 'Rezervasyonlar yükleniyor...')
              : hasBlockingError
                  ? ErrorView(
                      message: communityRepo.error!,
                      onRetry: _reload,
                    )
                  : TabBarView(
                      children: [
                        _buildCreateFormTab(
                          tabContext,
                          activeFacilities,
                          allReservations,
                          isAdmin: false,
                          targetTabAfterSubmit: 1,
                        ),
                        _buildReservationList(
                          context,
                          myReservations,
                          allFacilities,
                          isAdmin: false,
                          emptyMessage:
                              'Henüz rezervasyon talebiniz bulunmuyor.',
                        ),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _buildCreateFormTab(
    BuildContext tabContext,
    List<FacilityModel> activeFacilities,
    List<ReservationModel> allReservations, {
    required bool isAdmin,
    required int targetTabAfterSubmit,
  }) {
    final appState = AppScope.of(tabContext);
    final selectedFacility = _effectiveFacility(activeFacilities);
    final start = _buildStart();
    final end = _buildEnd();
    final validRange = end.isAfter(start);
    final isPastStart = start.isBefore(DateTime.now());
    final colorScheme = Theme.of(tabContext).colorScheme;
    final textTheme = Theme.of(tabContext).textTheme;

    bool withinHours = true;
    int confirmedGuests = 0;
    int pendingGuests = 0;
    int remaining = 0;
    List<ReservationModel> dayReservations = const [];

    if (selectedFacility != null) {
      withinHours = _isWithinOperatingHours(
        selectedFacility,
        _startTime,
        _endTime,
      );
      dayReservations = _getDayReservations(
        allReservations,
        selectedFacility.id,
        _selectedDate,
      );
      if (validRange) {
        confirmedGuests = appState.communityRepository.getConfirmedGuestCount(
          facilityId: selectedFacility.id,
          startTime: start,
          endTime: end,
        );
        pendingGuests = appState.communityRepository.getPendingGuestCount(
          facilityId: selectedFacility.id,
          startTime: start,
          endTime: end,
        );
        remaining = selectedFacility.maxCapacity - confirmedGuests;
      }
    }

    final requested = _parsedGuestCount;
    final exceedsMaxCapacity =
        selectedFacility != null && requested > selectedFacility.maxCapacity;
    final capacityExceeded =
        selectedFacility != null && validRange && requested > remaining;

    final canSubmit = selectedFacility != null &&
        !_isSubmitting &&
        validRange &&
        !isPastStart &&
        withinHours &&
        requested >= 1 &&
        !exceedsMaxCapacity &&
        !capacityExceeded;

    final formCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isAdmin ? 'Yeni Rezervasyon Oluştur' : 'Rezervasyon Talebi',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            if (selectedFacility == null)
              Text(
                'Şu anda aktif ortak alan bulunmuyor.',
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.error,
                ),
              )
            else ...[
              KeyedSubtree(
                key: ValueKey(
                  'facility_dropdown_${selectedFacility.id}_${activeFacilities.length}',
                ),
                child: DropdownButtonFormField<String>(
                  key: const Key('reservation_facility_dropdown'),
                  isExpanded: true,
                  initialValue: selectedFacility.id,
                  decoration: const InputDecoration(
                    labelText: 'Ortak Alan Seçiniz',
                  ),
                  items: activeFacilities
                      .map(
                        (f) => DropdownMenuItem(
                          value: f.id,
                          child: Text(
                            '${f.name} (${f.openTime}-${f.closeTime} • Maks: ${f.maxCapacity} kişi)',
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _isSubmitting
                      ? null
                      : (val) => _onFacilityChanged(val, activeFacilities),
                ),
              ),
              if (selectedFacility.description.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  selectedFacility.description.trim(),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today_outlined),
                title: const Text('Tarih'),
                subtitle: Text(DateFormatter.formatDate(_selectedDate)),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: _isSubmitting ? null : _pickDate,
              ),
              Row(
                children: [
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.schedule_outlined),
                      title: const Text(
                        'Başlangıç',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(_formatTimeOfDay(_startTime)),
                      onTap: _isSubmitting ? null : _pickStartTime,
                    ),
                  ),
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.schedule_outlined),
                      title: const Text(
                        'Bitiş',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(_formatTimeOfDay(_endTime)),
                      onTap: _isSubmitting ? null : _pickEndTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton.outlined(
                    tooltip: 'Azalt',
                    onPressed: _isSubmitting
                        ? null
                        : () => _stepGuestCount(
                              -1,
                              selectedFacility.maxCapacity,
                            ),
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('reservation_guest_count_field'),
                      controller: _guestCountController,
                      enabled: !_isSubmitting,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Kişi Sayısı',
                        prefixIcon: Icon(Icons.groups_outlined),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Artır',
                    onPressed: _isSubmitting
                        ? null
                        : () => _stepGuestCount(
                              1,
                              selectedFacility.maxCapacity,
                            ),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (!validRange)
                _buildWarningText(
                  tabContext,
                  'Bitiş saati başlangıç saatinden sonra olmalıdır.',
                )
              else if (isPastStart)
                _buildWarningText(
                  tabContext,
                  'Geçmiş tarih veya saat için rezervasyon oluşturulamaz.',
                )
              else if (!withinHours)
                _buildWarningText(
                  tabContext,
                  'Seçilen saatler tesisin çalışma saatleri (${selectedFacility.openTime}-${selectedFacility.closeTime}) dışında.',
                )
              else if (requested < 1)
                _buildWarningText(
                  tabContext,
                  'Kişi sayısı en az 1 olmalıdır.',
                )
              else if (exceedsMaxCapacity)
                _buildWarningText(
                  tabContext,
                  'Kişi sayısı tesisin maksimum kapasitesini (${selectedFacility.maxCapacity} kişi) aşamaz.',
                ),
              if (validRange) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (capacityExceeded || remaining <= 0)
                        ? colorScheme.errorContainer
                        : colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAdmin
                            ? 'Seçili Saat Doluluğu'
                            : 'Dairenizin Seçili Saat Durumu',
                        style: textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: (capacityExceeded || remaining <= 0)
                              ? colorScheme.onErrorContainer
                              : colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isAdmin
                            ? 'Onaylı: $confirmedGuests / ${selectedFacility.maxCapacity} kişi • Kalan: ${remaining < 0 ? 0 : remaining} kişi'
                                '${pendingGuests > 0 ? ' • Onay bekleyen: $pendingGuests kişi' : ''}'
                            : 'Dairenize ait onaylı: $confirmedGuests / ${selectedFacility.maxCapacity} kişi'
                                '${pendingGuests > 0 ? ' • Bekleyen: $pendingGuests kişi' : ''}. '
                                'Tesisin toplam doluluğu yönetici onayında kontrol edilir.',
                        style: textTheme.bodySmall?.copyWith(
                          color: (capacityExceeded || remaining <= 0)
                              ? colorScheme.onErrorContainer
                              : colorScheme.onPrimaryContainer,
                        ),
                      ),
                      if (capacityExceeded) ...[
                        const SizedBox(height: 4),
                        Text(
                          isAdmin
                              ? (remaining <= 0
                                  ? 'Bu saat aralığında boş kontenjan kalmamış.'
                                  : 'Talep edilen kişi sayısı kalan kontenjanı ($remaining kişi) aşıyor.')
                              : (remaining <= 0
                                  ? 'Dairenizin bu saat aralığındaki onaylı rezervasyonları tesis kapasitesine ulaşıyor.'
                                  : 'Talep edilen kişi sayısı, dairenizin onaylı kayıtlarıyla birlikte tesis kapasitesini (${selectedFacility.maxCapacity} kişi) aşıyor.'),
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
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('create_reservation_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                ),
                onPressed: canSubmit
                    ? () {
                        final controller =
                            DefaultTabController.maybeOf(tabContext);
                        _createReservation(
                          activeFacilities,
                          tabController: controller,
                          targetTabIndex: targetTabAfterSubmit,
                        );
                      }
                    : null,
                child: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        isAdmin ? 'Rezerve Et ve Onayla' : 'Talep Gönder',
                      ),
              ),
            ],
          ],
        ),
      ),
    );

    final scheduleCard = selectedFacility != null
        ? _buildDayScheduleCard(
            tabContext,
            selectedFacility,
            dayReservations,
            isAdmin: isAdmin,
          )
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop =
            MediaQuery.sizeOf(tabContext).width >= AppTheme.desktopBreakpoint;
        final baseHPad = isDesktop ? 24.0 : 16.0;
        final extraHPad = (constraints.maxWidth - AppTheme.maxContentWidth) / 2;
        final hPad = extraHPad > baseHPad ? extraHPad : baseHPad;
        final vPad = isDesktop ? 20.0 : 16.0;
        final contentWidth = constraints.maxWidth - (hPad * 2);
        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            children: [
              if (scheduleCard == null)
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: formCard,
                  ),
                )
              else if (contentWidth >= 820)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: formCard),
                    const SizedBox(width: 16),
                    Expanded(flex: 5, child: scheduleCard),
                  ],
                )
              else ...[
                formCard,
                const SizedBox(height: 16),
                scheduleCard,
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildWarningText(BuildContext context, String message) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline,
            size: 16,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayScheduleCard(
    BuildContext context,
    FacilityModel facility,
    List<ReservationModel> dayReservations, {
    required bool isAdmin,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.event_note_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isAdmin
                        ? 'Günün Doluluk Özeti (${DateFormatter.formatDate(_selectedDate)})'
                        : 'Dairenizin Gündeki Kayıtları (${DateFormatter.formatDate(_selectedDate)})',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${facility.name} • Çalışma saatleri: ${facility.openTime}-${facility.closeTime} • Kapasite: ${facility.maxCapacity} kişi',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            if (dayReservations.isEmpty)
              Text(
                isAdmin
                    ? 'Bu tarihte kayıtlı onaylı veya bekleyen rezervasyon bulunmuyor.'
                    : 'Bu tarihte dairenize ait onaylı veya bekleyen rezervasyon bulunmuyor. Tesisin toplam doluluğu yönetici onayında kontrol edilir.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: dayReservations.map((r) {
                  final isConfirmed = r.status == 'confirmed';
                  final chipColor = isConfirmed ? Colors.green : Colors.orange;
                  final statusText = isConfirmed ? 'onaylı' : 'bekliyor';
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: chipColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: chipColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      '${_formatHourMinute(r.startTime)}-${_formatHourMinute(r.endTime)} • ${r.guestCount} kişi ($statusText)',
                      style: textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (!isAdmin) ...[
                const SizedBox(height: 8),
                Text(
                  'Yalnızca kendi dairenizin kayıtları gösterilir; tesisin toplam doluluğu yönetici onayında kontrol edilir.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReservationList(
    BuildContext context,
    List<ReservationModel> list,
    List<FacilityModel> allFacilities, {
    required bool isAdmin,
    required String emptyMessage,
  }) {
    if (list.isEmpty) {
      return _buildRefreshableEmpty(
        icon: Icons.event_busy_outlined,
        message: emptyMessage,
      );
    }

    final appState = AppScope.of(context);
    final currentUserId = appState.authRepository.currentUser?.id;
    final apartments = appState.adminRepository.apartments;
    final users = appState.adminRepository.users;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop =
            MediaQuery.sizeOf(context).width >= AppTheme.desktopBreakpoint;
        final baseHPad = isDesktop ? 24.0 : 16.0;
        final extraHPad = (constraints.maxWidth - AppTheme.maxContentWidth) / 2;
        final hPad = extraHPad > baseHPad ? extraHPad : baseHPad;
        final vPad = isDesktop ? 20.0 : 16.0;

        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            itemCount: list.length,
            itemBuilder: (context, index) {
              final res = list[index];
              final facility = _findAnyFacility(allFacilities, res.facilityId);
              final facilityName = facility?.name ?? 'Ortak Alan';
              final apartment = _findApartment(apartments, res.apartmentId);
              final requester = _findUser(users, res.userId);
              final isProcessing = _processingReservationIds.contains(res.id);
              final canCancel =
                  (res.status == 'pending' || res.status == 'confirmed') &&
                      (isAdmin || res.userId == currentUserId);

              int confirmedOthers = 0;
              int remainingForApproval = facility?.maxCapacity ?? 0;
              bool cannotApproveCapacity = false;
              if (isAdmin && res.status == 'pending' && facility != null) {
                confirmedOthers =
                    appState.communityRepository.getConfirmedGuestCount(
                  facilityId: res.facilityId,
                  startTime: res.startTime,
                  endTime: res.endTime,
                  excludeReservationId: res.id,
                );
                remainingForApproval = facility.maxCapacity - confirmedOthers;
                cannotApproveCapacity = res.guestCount > remainingForApproval;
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
                              facilityName,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusChip(
                            label: _statusLabel(res.status),
                            color: _statusColor(res.status),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.schedule, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${DateFormatter.formatDate(res.startTime)} • ${_formatHourMinute(res.startTime)} - ${_formatHourMinute(res.endTime)}',
                              style: textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.groups_outlined, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            '${res.guestCount} kişi'
                            '${facility != null ? ' (Kapasite: ${facility.maxCapacity})' : ''}',
                            style: textTheme.bodyMedium,
                          ),
                        ],
                      ),
                      if (isAdmin) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.person_outline, size: 16),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${requester?.fullName ?? 'Kullanıcı'}'
                                '${apartment != null ? ' • Daire No: ${apartment.doorNumber}' : ''}',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (isAdmin &&
                          res.status == 'pending' &&
                          facility != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          cannotApproveCapacity
                              ? 'Kapasite yetersiz: Onaylı $confirmedOthers/${facility.maxCapacity} kişi (Kalan: ${remainingForApproval < 0 ? 0 : remainingForApproval} kişi).'
                              : 'Onaylı doluluk: $confirmedOthers/${facility.maxCapacity} kişi (Kalan: $remainingForApproval kişi).',
                          style: textTheme.bodySmall?.copyWith(
                            fontWeight: cannotApproveCapacity
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: cannotApproveCapacity
                                ? colorScheme.error
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (res.adminNote != null &&
                          res.adminNote!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Yönetici Notu: ${res.adminNote}',
                          style: textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if ((isAdmin && res.status == 'pending') ||
                          canCancel) ...[
                        const Divider(height: 20),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.end,
                          children: [
                            if (isAdmin && res.status == 'pending') ...[
                              OutlinedButton.icon(
                                key: Key('reject_reservation_${res.id}'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  foregroundColor: colorScheme.error,
                                  side: BorderSide(color: colorScheme.error),
                                ),
                                onPressed: isProcessing
                                    ? null
                                    : () => _rejectReservation(res),
                                icon: const Icon(Icons.close, size: 18),
                                label: const Text('Reddet'),
                              ),
                              FilledButton.icon(
                                key: Key('approve_reservation_${res.id}'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                ),
                                onPressed:
                                    (isProcessing || cannotApproveCapacity)
                                        ? null
                                        : () => _approveReservation(res),
                                icon: isProcessing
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
                            if (canCancel)
                              TextButton.icon(
                                key: Key('cancel_reservation_${res.id}'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                                onPressed: isProcessing
                                    ? null
                                    : () => _cancelReservation(res),
                                icon: const Icon(
                                  Icons.cancel_outlined,
                                  size: 18,
                                ),
                                label: const Text('İptal Et'),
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
      },
    );
  }
}

class _RejectReservationDialog extends StatefulWidget {
  const _RejectReservationDialog();

  @override
  State<_RejectReservationDialog> createState() =>
      _RejectReservationDialogState();
}

class _RejectReservationDialogState extends State<_RejectReservationDialog> {
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rezervasyonu Reddet'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.maxFormWidth),
        child: SingleChildScrollView(
          child: TextField(
            controller: _noteController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Red nedeni (opsiyonel)',
              hintText: 'Örn: Bakım çalışması nedeniyle kapalı.',
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 40),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.of(context).pop(_noteController.text),
          child: const Text('Reddet'),
        ),
      ],
    );
  }
}
