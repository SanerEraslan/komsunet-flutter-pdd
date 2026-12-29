// P-11.3 – Kalıcı oy kontrollü, gerçek sayımlı ve sekmeli anket ekranı
import 'package:flutter/material.dart';

import '../../core/utils/date_formatter.dart';
import '../../models/poll_model.dart';
import '../../models/poll_vote_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';

class PollVoteScreen extends StatefulWidget {
  const PollVoteScreen({super.key});

  @override
  State<PollVoteScreen> createState() => _PollVoteScreenState();
}

class _PollVoteScreenState extends State<PollVoteScreen> {
  final Map<String, String> _selectedOptions = {};
  final Set<String> _submittingPollIds = {};
  final Set<String> _adminPreviewPollIds = {};

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  Future<void> _refresh() async {
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    final siteId = user?.siteId;
    if (user == null || siteId == null || siteId.isEmpty) return;
    await appState.communityRepository.loadAll(
      siteId,
      userId: user.id,
      roleId: user.roleId,
      apartmentId: user.apartmentId,
    );
  }

  Future<void> _vote(PollModel poll) async {
    if (_submittingPollIds.contains(poll.id)) return;
    final optionId = _selectedOptions[poll.id];
    if (optionId == null || optionId.isEmpty) {
      showMessage(context, 'Lütfen bir seçenek işaretleyiniz.', isError: true);
      return;
    }

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;

    if (!poll.isActive || poll.expiresAt.isBefore(DateTime.now())) {
      showMessage(
        context,
        'Bu anketin oy kullanma süresi dolmuş veya oylamaya kapatılmıştır.',
        isError: true,
      );
      return;
    }

    if (appState.communityRepository.hasUserVoted(poll.id, user.id)) {
      showMessage(context, 'Bu ankette zaten oy kullandınız.', isError: true);
      return;
    }

    setState(() => _submittingPollIds.add(poll.id));
    final vote = PollVoteModel(
      id: '${poll.id}_${user.id}',
      pollId: poll.id,
      siteId: user.siteId,
      userId: user.id,
      apartmentId: user.apartmentId ?? '',
      optionId: optionId,
      votedAt: DateTime.now(),
    );

    try {
      await appState.communityRepository.votePoll(vote);
      if (mounted) {
        _selectedOptions.remove(poll.id);
        showMessage(context, 'Oyunuz kaydedildi.');
      }
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) {
        setState(() => _submittingPollIds.remove(poll.id));
      }
    }
  }

  Future<void> _togglePollActive(PollModel poll) async {
    final willClose = poll.isActive;
    if (willClose) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Anketi Kapat',
        message:
            '"${poll.question}" anketini oylamaya kapatmak istediğinize emin misiniz?',
        confirmText: 'Kapat',
        isDestructive: true,
      );
      if (!confirmed || !mounted) return;
    }

    try {
      await AppScope.read(context)
          .communityRepository
          .togglePollActive(poll.id, !poll.isActive);
      if (mounted) {
        showMessage(
          context,
          willClose ? 'Anket oylamaya kapatıldı.' : 'Anket yeniden açıldı.',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    }
  }

  Future<void> _deletePoll(PollModel poll) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Anketi Sil',
      message:
          '"${poll.question}" anketini silmek istediğinize emin misiniz? Bu işlem geri alınamaz.',
      confirmText: 'Sil',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await AppScope.read(context).communityRepository.deletePoll(poll.id);
      if (mounted) showMessage(context, 'Anket silindi.');
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final communityRepo = appState.communityRepository;
    final authRepo = appState.authRepository;
    final userId = authRepo.currentUser?.id ?? '';
    final isAdmin = authRepo.isAdmin;
    final now = DateTime.now();

    final activePolls = communityRepo.polls
        .where((p) => p.isActive && !p.expiresAt.isBefore(now))
        .toList()
      ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));

    final endedPolls = communityRepo.polls
        .where((p) => !p.isActive || p.expiresAt.isBefore(now))
        .toList()
      ..sort((a, b) => b.expiresAt.compareTo(a.expiresAt));

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Anketler'),
          actions: [
            IconButton(
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh),
              onPressed: _refresh,
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: 'Aktif (${activePolls.length})'),
              Tab(text: 'Sona Eren (${endedPolls.length})'),
            ],
          ),
        ),
        body: communityRepo.isLoading && communityRepo.polls.isEmpty
            ? const LoadingView(message: 'Anketler yükleniyor...')
            : communityRepo.error != null && communityRepo.polls.isEmpty
                ? ErrorView(
                    message: communityRepo.error!,
                    onRetry: _refresh,
                  )
                : TabBarView(
                    children: [
                      _buildPollList(
                        activePolls,
                        userId: userId,
                        isAdmin: isAdmin,
                        isEndedList: false,
                        emptyMessage: 'Şu anda aktif bir anket bulunmuyor.',
                      ),
                      _buildPollList(
                        endedPolls,
                        userId: userId,
                        isAdmin: isAdmin,
                        isEndedList: true,
                        emptyMessage: 'Henüz sona eren bir anket bulunmuyor.',
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildPollList(
    List<PollModel> polls, {
    required String userId,
    required bool isAdmin,
    required bool isEndedList,
    required String emptyMessage,
  }) {
    if (polls.isEmpty) {
      return EmptyState(
        icon: Icons.poll_outlined,
        message: emptyMessage,
      );
    }

    final communityRepo = AppScope.of(context).communityRepository;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: polls.length,
        itemBuilder: (context, index) {
          final poll = polls[index];
          final userVote = communityRepo.getUserVote(poll.id, userId);
          final voteCounts = communityRepo.getVoteCountsForPoll(poll.id);
          final totalVotes = communityRepo.getTotalVotesForPoll(poll.id);
          final isExpired = poll.expiresAt.isBefore(DateTime.now());
          final isClosed = !poll.isActive || isExpired;
          final isSubmitting = _submittingPollIds.contains(poll.id);
          final showResults = isClosed ||
              userVote != null ||
              (isAdmin && _adminPreviewPollIds.contains(poll.id));

          return _buildPollCard(
            poll,
            userVote: userVote,
            voteCounts: voteCounts,
            totalVotes: totalVotes,
            isClosed: isClosed,
            isExpired: isExpired,
            isAdmin: isAdmin,
            isSubmitting: isSubmitting,
            showResults: showResults,
          );
        },
      ),
    );
  }

  Widget _buildPollCard(
    PollModel poll, {
    required PollVoteModel? userVote,
    required Map<String, int> voteCounts,
    required int totalVotes,
    required bool isClosed,
    required bool isExpired,
    required bool isAdmin,
    required bool isSubmitting,
    required bool showResults,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final canVote = !isClosed && userVote == null;

    final parsedOptions = poll.options
        .whereType()
        .map(
          (opt) => (
            id: opt['id']?.toString() ?? '',
            text: opt['text']?.toString() ?? '',
          ),
        )
        .where((opt) => opt.id.isNotEmpty)
        .toList();

    var maxVotes = 0;
    for (final opt in parsedOptions) {
      final count = voteCounts[opt.id] ?? 0;
      if (count > maxVotes) maxVotes = count;
    }

    final String statusLabel;
    final Color statusColor;
    if (!poll.isActive) {
      statusLabel = 'Kapatıldı';
      statusColor = Colors.grey;
    } else if (isExpired) {
      statusLabel = 'Süresi Doldu';
      statusColor = Colors.blueGrey;
    } else if (userVote != null) {
      statusLabel = 'Oy Kullanıldı';
      statusColor = Colors.green;
    } else {
      statusLabel = 'Aktif';
      statusColor = Colors.indigo;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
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
                    poll.question,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(label: statusLabel, color: statusColor),
                if (isAdmin)
                  PopupMenuButton<String>(
                    tooltip: 'Anket İşlemleri',
                    onSelected: (action) {
                      if (action == 'toggle') {
                        _togglePollActive(poll);
                      } else if (action == 'delete') {
                        _deletePoll(poll);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'toggle',
                        child: Text(
                          poll.isActive ? 'Oylamayı Kapat' : 'Yeniden Aç',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Anketi Sil'),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Son Tarih: ${DateFormatter.formatDateTime(poll.expiresAt)}',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (parsedOptions.isEmpty)
              Text(
                'Bu ankette tanımlı seçenek bulunamadı.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                ),
              )
            else if (showResults) ...[
              ...parsedOptions.map((opt) {
                final count = voteCounts[opt.id] ?? 0;
                final isMyChoice = userVote?.optionId == opt.id;
                final isLeader =
                    isClosed && totalVotes > 0 && count == maxVotes;
                final ratio = totalVotes > 0 ? count / totalVotes : 0.0;
                final percent = (ratio * 100).round();

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isMyChoice) ...[
                            Icon(
                              Icons.check_circle,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              isMyChoice
                                  ? '${opt.text} (Sizin oyunuz)'
                                  : opt.text,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: (isMyChoice || isLeader)
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$count oy (%$percent)',
                            style: textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio.clamp(0.0, 1.0),
                          minHeight: 10,
                          color: isMyChoice
                              ? colorScheme.primary
                              : isLeader
                                  ? Colors.green
                                  : null,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Toplam $totalVotes oy',
                    style: textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (isAdmin && canVote)
                    TextButton(
                      onPressed: () {
                        setState(() => _adminPreviewPollIds.remove(poll.id));
                      },
                      child: const Text('Oy Ekranına Dön'),
                    ),
                ],
              ),
            ] else ...[
              IgnorePointer(
                ignoring: isSubmitting,
                child: Opacity(
                  opacity: isSubmitting ? 0.6 : 1.0,
                  child: RadioGroup<String>(
                    groupValue: _selectedOptions[poll.id],
                    onChanged: (val) {
                      if (!isSubmitting && val != null) {
                        setState(() => _selectedOptions[poll.id] = val);
                      }
                    },
                    child: Column(
                      children: parsedOptions.map((opt) {
                        return RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: opt.id,
                          title: Text(opt.text),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    key: Key('vote_poll_button_${poll.id}'),
                    onPressed: isSubmitting ? null : () => _vote(poll),
                    child: isSubmitting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Oy Ver'),
                  ),
                  if (isAdmin)
                    TextButton.icon(
                      onPressed: () {
                        setState(() => _adminPreviewPollIds.add(poll.id));
                      },
                      icon: const Icon(Icons.bar_chart_outlined, size: 18),
                      label: Text('Sonuçlar ($totalVotes)'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}