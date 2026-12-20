import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/deferred_sms_interpretation.dart';
import '../../../../sms_parser/domain/models/sms_bank_format.dart';
import '../../../core/theme/app_theme.dart';
import '../models/supported_sync_bank.dart';
import '../view_models/sms_sync_coordinator.dart';

/// Screen for inspecting deferred SMS records, understanding permanent failures
/// and uncertain idempotency outcomes, manually retrying eligible records, and
/// dismissing records safely.
class DeferredSmsRecoveryView extends StatefulWidget {
  /// Creates a [DeferredSmsRecoveryView].
  const DeferredSmsRecoveryView({super.key, required this.coordinator});

  /// Coordinator backing deferred record state, safe recovery, and sync.
  final SmsSyncCoordinator coordinator;

  @override
  State<DeferredSmsRecoveryView> createState() =>
      _DeferredSmsRecoveryViewState();
}

class _DeferredSmsRecoveryViewState extends State<DeferredSmsRecoveryView> {
  Future<void> _retryRecord(DeferredSmsInterpretation record) async {
    final bool ok = await widget.coordinator.retryDeferredRecord(record.id);
    if (!mounted) {
      return;
    }
    _showSnack(
      ok
          ? 'Deferred SMS queued for retry.'
          : (widget.coordinator.errorMessage ??
                'This deferred SMS is not eligible for manual retry.'),
      isError: !ok,
    );
  }

  Future<void> _dismissRecord(DeferredSmsInterpretation record) async {
    final bool ok = await widget.coordinator.dismissDeferredRecord(record.id);
    if (!mounted) {
      return;
    }
    _showSnack(
      ok
          ? 'Deferred SMS dismissed and content scrubbed.'
          : (widget.coordinator.errorMessage ??
                'Could not dismiss deferred SMS right now.'),
      isError: !ok,
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? colorScheme.error : null,
        ),
      );
  }

  static List<DeferredSmsInterpretation> _sortRecords(
    List<DeferredSmsInterpretation> records,
  ) {
    int rank(DeferredSmsInterpretation item) {
      if (item.isUncertain &&
          item.processingStatus == DeferredSmsProcessingStatus.failed) {
        return 0;
      }
      if (item.processingStatus == DeferredSmsProcessingStatus.failed) {
        return 1;
      }
      if (item.processingStatus == DeferredSmsProcessingStatus.processing ||
          item.processingStatus.isRunnable) {
        return 2;
      }
      return 3;
    }

    final List<DeferredSmsInterpretation> copy =
        List<DeferredSmsInterpretation>.of(records);
    copy.sort((DeferredSmsInterpretation a, DeferredSmsInterpretation b) {
      final int byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) {
        return byRank;
      }
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return copy;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Deferred SMS Recovery'),
        actions: [
          IconButton(
            tooltip: 'Refresh Deferred Records',
            onPressed: widget.coordinator.isSyncing
                ? null
                : () => widget.coordinator.refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.coordinator,
          builder: (BuildContext context, Widget? child) {
            final List<DeferredSmsInterpretation> records = _sortRecords(
              widget.coordinator.deferredRecords,
            );
            final DateTime now = widget.coordinator.currentTime();

            return CustomScrollView(
              slivers: [
                if (widget.coordinator.isSyncing || widget.coordinator.isSaving)
                  const SliverToBoxAdapter(child: LinearProgressIndicator()),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _RecoveryOverviewBanner(
                      failedCount: widget.coordinator.deferredFailedCount,
                      uncertainCount: widget.coordinator.deferredUncertainCount,
                      activeRetryCount:
                          widget.coordinator.deferredActiveRetryCount,
                    ),
                  ),
                ),
                if (records.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyDeferredState(
                      textTheme: textTheme,
                      colorScheme: colorScheme,
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.lg,
                    ),
                    sliver: SliverList.separated(
                      itemCount: records.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (BuildContext context, int index) {
                        final DeferredSmsInterpretation record = records[index];
                        return _DeferredRecoveryCard(
                          record: record,
                          now: now,
                          isBusy:
                              widget.coordinator.isSaving ||
                              widget.coordinator.isSyncing,
                          onRetry: () => _retryRecord(record),
                          onDismiss: () => _dismissRecord(record),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RecoveryOverviewBanner extends StatelessWidget {
  const _RecoveryOverviewBanner({
    required this.failedCount,
    required this.uncertainCount,
    required this.activeRetryCount,
  });

  final int failedCount;
  final int uncertainCount;
  final int activeRetryCount;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Deferred Queue Status',
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Raw SMS text is never displayed here. Retried messages still '
              'pass trusted-sender checks, validation, account matching, and '
              'manual review.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                _CountChip(label: 'Scheduled: $activeRetryCount'),
                _CountChip(label: 'Failed: $failedCount'),
                _CountChip(label: 'Uncertain: $uncertainCount'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Text(
        label,
        style: textTheme.labelSmall?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DeferredRecoveryCard extends StatelessWidget {
  const _DeferredRecoveryCard({
    required this.record,
    required this.now,
    required this.isBusy,
    required this.onRetry,
    required this.onDismiss,
  });

  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy · hh:mm a');

  final DeferredSmsInterpretation record;
  final DateTime now;
  final bool isBusy;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  String _resolveTrustedBankLabel() {
    if (!record.hasVerifiedTrustedSender || record.bankFormat == null) {
      return 'Unclassified / Untrusted sender';
    }
    return SupportedSyncBank.displayNameForId(
      record.bankFormat!,
      legacyResolver: (String id) {
        for (final SmsBankFormat format in SmsBankFormat.values) {
          if (format.name == id) {
            return format.bankName;
          }
        }
        return null;
      },
    );
  }

  String _statusLabel() {
    if (record.isUncertain &&
        record.processingStatus == DeferredSmsProcessingStatus.failed) {
      return 'Uncertain';
    }
    return switch (record.processingStatus) {
      DeferredSmsProcessingStatus.queued => 'Queued',
      DeferredSmsProcessingStatus.deferred => 'Scheduled Retry',
      DeferredSmsProcessingStatus.processing => 'Processing',
      DeferredSmsProcessingStatus.failed => 'Failed',
      DeferredSmsProcessingStatus.resolved => 'Resolved',
      DeferredSmsProcessingStatus.discarded => 'Discarded',
    };
  }

  Color _statusColor(ColorScheme colorScheme) {
    if (record.isUncertain &&
        record.processingStatus == DeferredSmsProcessingStatus.failed) {
      return const Color(0xFFFBBF24);
    }
    return switch (record.processingStatus) {
      DeferredSmsProcessingStatus.queued ||
      DeferredSmsProcessingStatus.deferred ||
      DeferredSmsProcessingStatus.processing => colorScheme.primary,
      DeferredSmsProcessingStatus.failed => colorScheme.error,
      DeferredSmsProcessingStatus.resolved => const Color(0xFF4ADE80),
      DeferredSmsProcessingStatus.discarded => colorScheme.onSurfaceVariant,
    };
  }

  String _failureClassificationLabel() {
    return switch (record.deferralReason) {
      DeferredSmsInterpretation.uncertainIdempotencyReason =>
        'Uncertain processing state (HTTP 409)',
      'llm_auth_failed' => 'Backend authentication failed',
      'llm_validation_rejected' => 'Validation rejected',
      'llm_ineligible_or_untrusted' => 'Untrusted or ineligible sender',
      'sender_body_conflict' => 'Conflicting sender and message bank',
      'legacy_unverified_sender_blocked' => 'Unverified legacy sender blocked',
      'llm_non_retryable_failure' => 'Permanent backend rejection',
      'unconfigured_or_unknown_sender' => 'Unconfigured or unknown sender',
      'unrecognized_trusted_bank_template' =>
        'Unrecognized trusted bank template',
      'expired' => 'Expired under retention policy',
      'dismissed_by_user' => 'Dismissed by user',
      'bank_disabled_by_settings' => 'Bank disabled in settings',
      'non_transaction_filtered' => 'Filtered as non-transaction',
      _ => 'Deferred for processing',
    };
  }

  String _recoveryExplanation({required bool canRetry}) {
    if (record.isUncertain &&
        record.processingStatus == DeferredSmsProcessingStatus.failed) {
      return 'Inspection only: this request cannot be safely replayed because '
          'the backend may have already processed it. Check your pending or '
          'recorded transactions before dismissing.';
    }
    if (canRetry) {
      return 'Manual retry available: retrying preserves the original '
          'idempotency key and requires normal validation and review.';
    }
    if (record.processingStatus.isTerminal) {
      return 'Already finalized; SMS content has been scrubbed.';
    }
    if (record.hasActiveProcessingLease(now: now)) {
      return 'Currently being processed by an active sync worker.';
    }
    if (!record.hasVerifiedTrustedSender) {
      return 'Manual retry unavailable: untrusted, unconfigured, or '
          'conflicting senders cannot be sent to Cloud AI.';
    }
    if (record.hasScrubbedContent) {
      return 'Manual retry unavailable: SMS content was scrubbed under your '
          'privacy retention policy.';
    }
    if (!record.expiresAt.isAfter(now)) {
      return 'Manual retry unavailable: retention window has expired.';
    }
    return 'Manual retry unavailable for this record state.';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color statusColor = _statusColor(colorScheme);
    final bool canRetry = record.isEligibleForManualRetry(now: now);
    final bool canDismiss = record.canDismissManually(now: now);
    final bool isUncertain =
        record.isUncertain &&
        record.processingStatus == DeferredSmsProcessingStatus.failed;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        side: BorderSide(
          color: isUncertain
              ? const Color(0xFFFBBF24).withValues(alpha: 0.7)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _resolveTrustedBankLabel(),
                        style: textTheme.titleSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _failureClassificationLabel(),
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: const BorderRadius.all(Radius.circular(12)),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    _statusLabel(),
                    style: textTheme.labelSmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _MetadataRow(label: 'Retries', value: '${record.retryCount}'),
            _MetadataRow(
              label: 'Last attempt',
              value: record.lastAttemptedAt != null
                  ? _dateFormat.format(record.lastAttemptedAt!)
                  : 'Not attempted yet',
            ),
            if (record.processingStatus.isRunnable &&
                record.nextRetryAt != null)
              _MetadataRow(
                label: 'Next retry',
                value: _dateFormat.format(record.nextRetryAt!),
              ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isUncertain
                    ? const Color(0xFFFBBF24).withValues(alpha: 0.12)
                    : colorScheme.surfaceContainerHighest,
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                border: Border.all(
                  color: isUncertain
                      ? const Color(0xFFFBBF24).withValues(alpha: 0.6)
                      : colorScheme.outlineVariant,
                ),
              ),
              child: Text(
                _recoveryExplanation(canRetry: canRetry),
                style: textTheme.bodySmall?.copyWith(
                  color: isUncertain
                      ? const Color(0xFFFBBF24)
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (canRetry || canDismiss) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.end,
                children: [
                  if (canDismiss)
                    TextButton(
                      onPressed: isBusy ? null : onDismiss,
                      style: TextButton.styleFrom(
                        foregroundColor: colorScheme.error,
                      ),
                      child: const Text('Dismiss'),
                    ),
                  if (canRetry)
                    FilledButton.tonal(
                      onPressed: isBusy ? null : onRetry,
                      child: const Text('Retry Now'),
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

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyDeferredState extends StatelessWidget {
  const _EmptyDeferredState({
    required this.textTheme,
    required this.colorScheme,
  });

  final TextTheme textTheme;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 48,
              color: colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No deferred SMS records',
              style: textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Messages waiting for retry, permanently failed items, and '
              'uncertain records will appear here for safe inspection.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
