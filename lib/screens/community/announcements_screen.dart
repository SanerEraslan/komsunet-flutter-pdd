// P-11.1 – Kategori filtreli, rozetli ve sabitlenmiş duyuruları öne çıkaran duyuru ekranı
import 'package:flutter/material.dart';

import '../../core/utils/date_formatter.dart';
import '../../models/announcement_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';
import 'create_announcement_poll_screen.dart';
import 'facilities_management_screen.dart';
import 'poll_vote_screen.dart';
import 'reservations_screen.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  static const _categories = ['Tümü', 'Acil', 'Genel', 'Bakım', 'Finans'];
  String _selectedCategory = 'Tümü';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  Future<void> _loadData({bool force = false}) async {
    if (!mounted) return;
    final appState = AppScope.read(context);
    final siteId = appState.authRepository.currentUser?.siteId;
    if (siteId == null || siteId.isEmpty) return;

    final repo = appState.communityRepository;
    if (!force &&
        (repo.isLoading ||
            repo.announcements.isNotEmpty ||
            repo.polls.isNotEmpty ||
            repo.facilities.isNotEmpty ||
            repo.reservations.isNotEmpty)) {
      return;
    }

    final authUser = AppScope.read(context).authRepository.currentUser;
    await repo.loadAll(
      siteId,
      userId: authUser?.id,
      roleId: authUser?.roleId,
      apartmentId: authUser?.apartmentId,
    );
  }

  Color _categoryColor(String category) {
    switch (category) {
      case 'Acil':
        return Colors.red;
      case 'Bakım':
        return Colors.orange;
      case 'Finans':
        return Colors.teal;
      case 'Genel':
      default:
        return Colors.indigo;
    }
  }

  IconData _categoryIcon(AnnouncementModel item) {
    if (item.isPinned) return Icons.push_pin_rounded;
    switch (item.category) {
      case 'Acil':
        return Icons.warning_amber_rounded;
      case 'Bakım':
        return Icons.build_circle_outlined;
      case 'Finans':
        return Icons.payments_outlined;
      case 'Genel':
      default:
        return Icons.campaign_rounded;
    }
  }

  Widget _buildBadgeIcon(IconData icon, int count) {
    if (count <= 0) return Icon(icon);
    return Badge(
      label: Text(count > 99 ? '99+' : '$count'),
      child: Icon(icon),
    );
  }

  void _showDetailSheet(BuildContext context, AnnouncementModel item) {
    final categoryColor = _categoryColor(item.category);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (item.isPinned)
                      Icon(
                        Icons.push_pin,
                        size: 18,
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                    StatusChip(label: item.category, color: categoryColor),
                    Text(
                      DateFormatter.formatDateTime(item.createdAt),
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SelectableText(
                  item.title,
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),
                SelectableText(
                  item.content,
                  style: Theme.of(ctx).textTheme.bodyLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRefreshableEmpty({
    required IconData icon,
    required String message,
    Widget? action,
  }) {
    return RefreshIndicator(
      onRefresh: () => _loadData(force: true),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EmptyState(icon: icon, message: message),
                    if (action != null) ...[
                      const SizedBox(height: 8),
                      action,
                    ],
                  ],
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
    final appState = AppScope.of(context);
    final communityRepo = appState.communityRepository;
    final authRepo = appState.authRepository;
    final isAdmin = authRepo.isAdmin;
    final userId = authRepo.currentUser?.id ?? '';
    final now = DateTime.now();

    final unvotedPollsCount = userId.isEmpty
        ? 0
        : communityRepo.polls
            .where(
              (p) =>
                  p.isActive &&
                  !p.expiresAt.isBefore(now) &&
                  !communityRepo.hasUserVoted(p.id, userId),
            )
            .length;

    final pendingReservationsCount = isAdmin
        ? communityRepo.reservations
            .where((r) => r.status == 'pending')
            .length
        : 0;

    final allSorted = List<AnnouncementModel>.from(communityRepo.announcements)
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });

    final filtered = _selectedCategory == 'Tümü'
        ? allSorted
        : allSorted.where((a) => a.category == _selectedCategory).toList();

    final showBlockingLoading =
        communityRepo.isLoading && communityRepo.announcements.isEmpty;
    final showBlockingError =
        communityRepo.error != null && communityRepo.announcements.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Duyurular'),
        actions: [
          IconButton(
            tooltip: 'Anketler',
            icon: _buildBadgeIcon(Icons.poll_outlined, unvotedPollsCount),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const PollVoteScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Ortak Alan Rezervasyon',
            icon: _buildBadgeIcon(
              Icons.event_available_outlined,
              pendingReservationsCount,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ReservationsScreen(),
              ),
            ),
          ),
          if (isAdmin)
            IconButton(
              key: const Key('manage_facilities_button'),
              tooltip: 'Ortak Alan Yönetimi',
              icon: const Icon(Icons.meeting_room_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const FacilitiesManagementScreen(),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              heroTag: 'create_announcement_fab',
              key: const Key('create_announcement_fab'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CreateAnnouncementPollScreen(),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Yeni Duyuru / Anket'),
            )
          : null,
      body: showBlockingLoading
          ? const LoadingView(message: 'Duyurular yükleniyor...')
          : showBlockingError
              ? ErrorView(
                  message: communityRepo.error!,
                  onRetry: () => _loadData(force: true),
                )
              : Column(
                  children: [
                    if (allSorted.isNotEmpty)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Row(
                          children: _categories.map((cat) {
                            final isSelected = _selectedCategory == cat;
                            final count = cat == 'Tümü'
                                ? allSorted.length
                                : allSorted
                                    .where((a) => a.category == cat)
                                    .length;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(count > 0 ? '$cat ($count)' : cat),
                                selected: isSelected,
                                onSelected: (_) =>
                                    setState(() => _selectedCategory = cat),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    Expanded(
                      child: allSorted.isEmpty
                          ? _buildRefreshableEmpty(
                              icon: Icons.campaign_outlined,
                              message:
                                  'Henüz yayınlanmış bir duyuru bulunmuyor.',
                            )
                          : filtered.isEmpty
                              ? _buildRefreshableEmpty(
                                  icon: Icons.filter_alt_off_outlined,
                                  message:
                                      '$_selectedCategory kategorisinde duyuru bulunmuyor.',
                                  action: TextButton(
                                    onPressed: () => setState(
                                      () => _selectedCategory = 'Tümü',
                                    ),
                                    child: const Text('Tümünü Göster'),
                                  ),
                                )
                              : RefreshIndicator(
                                  onRefresh: () => _loadData(force: true),
                                  child: ListView.builder(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    padding: EdgeInsets.fromLTRB(
                                      16,
                                      12,
                                      16,
                                      isAdmin ? 96 : 16,
                                    ),
                                    itemCount: filtered.length,
                                    itemBuilder: (context, index) {
                                      final item = filtered[index];
                                      final categoryColor =
                                          _categoryColor(item.category);
                                      final isUrgent = item.category == 'Acil';

                                      return Card(
                                        margin:
                                            const EdgeInsets.only(bottom: 12),
                                        shape: isUrgent
                                            ? RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                side: BorderSide(
                                                  color: Colors.red.withValues(
                                                    alpha: 0.45,
                                                  ),
                                                ),
                                              )
                                            : null,
                                        child: ListTile(
                                          key: Key(
                                            'announcement_item_${item.id}',
                                          ),
                                          contentPadding:
                                              const EdgeInsets.all(16),
                                          leading: CircleAvatar(
                                            backgroundColor:
                                                categoryColor.withValues(
                                              alpha: 0.14,
                                            ),
                                            foregroundColor: categoryColor,
                                            child: Icon(_categoryIcon(item)),
                                          ),
                                          title: Text(
                                            item.title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          subtitle: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const SizedBox(height: 6),
                                              Text(
                                                item.content,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 8),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  StatusChip(
                                                    label: item.category,
                                                    color: categoryColor,
                                                  ),
                                                  if (item.isPinned)
                                                    Text(
                                                      'Sabitlenmiş',
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                            color: Theme.of(
                                                              context,
                                                            )
                                                                .colorScheme
                                                                .primary,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                    ),
                                                  Text(
                                                    DateFormatter.formatDate(
                                                      item.createdAt,
                                                    ),
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: Theme.of(
                                                            context,
                                                          )
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          onTap: () =>
                                              _showDetailSheet(context, item),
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