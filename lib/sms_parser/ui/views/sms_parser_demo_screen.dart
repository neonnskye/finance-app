import 'package:material_ui/material_ui.dart';

import '../../../ui/core/theme/app_theme.dart';
import '../../domain/models/parsed_sms_transaction.dart';
import '../../domain/services/sms_transaction_parser.dart';
import '../../domain/services/sms_transaction_validator.dart';
import '../view_models/sms_parser_demo_view_model.dart';
import 'sms_transaction_review_screen.dart';
import 'widgets/confirmed_transaction_card.dart';
import 'widgets/mock_sms_selector_card.dart';
import 'widgets/parse_failure_card.dart';
import 'widgets/parsed_transaction_card.dart';
import 'widgets/temporary_transaction_history_section.dart';
import 'widgets/temporary_transactions_summary_card.dart';
import 'widgets/validation_feedback_card.dart';

/// Standalone demo screen for testing mock bank SMS parsing and validation.
class SmsParserDemoScreen extends StatefulWidget {
  /// Creates an [SmsParserDemoScreen].
  ///
  /// When [viewModel] is omitted, the screen creates and disposes its own
  /// [SmsParserDemoViewModel].
  const SmsParserDemoScreen({super.key, this.viewModel});

  /// Optional externally managed view model for testing or state sharing.
  final SmsParserDemoViewModel? viewModel;

  @override
  State<SmsParserDemoScreen> createState() => _SmsParserDemoScreenState();
}

class _SmsParserDemoScreenState extends State<SmsParserDemoScreen> {
  late final SmsParserDemoViewModel _viewModel;
  late final bool _ownsViewModel;

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel = widget.viewModel ?? SmsParserDemoViewModel();
  }

  @override
  void dispose() {
    if (_ownsViewModel) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  Future<void> _openReviewScreen(ParsedSmsTransaction transaction) async {
    final ParsedSmsTransaction? confirmed = await Navigator.of(context)
        .push<ParsedSmsTransaction>(
          MaterialPageRoute<ParsedSmsTransaction>(
            builder: (BuildContext context) => SmsTransactionReviewScreen(
              transaction: transaction,
              validator: _viewModel.validator,
            ),
          ),
        );

    if (!mounted || confirmed == null) {
      return;
    }

    final SmsAddTransactionStatus status = _viewModel
        .confirmReviewedTransaction(confirmed);
    final String message = switch (status) {
      SmsAddTransactionStatus.added =>
        'Transaction saved to temporary demo storage.',
      SmsAddTransactionStatus.duplicate =>
        'This transaction is already in temporary storage.',
      SmsAddTransactionStatus.invalid =>
        'Transaction failed validation and was not saved.',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmClearAll() async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final int count = _viewModel.confirmedCount;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: colorScheme.surfaceContainerHigh,
          title: const Text('Clear all transactions?'),
          content: Text(
            'Remove all $count confirmed '
            '${count == 1 ? 'transaction' : 'transactions'} from temporary '
            'demo memory? This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              child: const Text('Clear All'),
            ),
          ],
        );
      },
    );

    if (!mounted || !(confirmed ?? false)) {
      return;
    }
    _viewModel.clearConfirmedTransactions();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (BuildContext context, Widget? child) {
            final SmsParseResult? parseResult = _viewModel.parseResult;
            final ParsedSmsTransaction? transaction =
                _viewModel.parsedTransaction;
            final SmsValidationResult? validationResult =
                _viewModel.validationResult;
            final ParsedSmsTransaction? confirmedTransaction =
                _viewModel.confirmedTransaction;

            return CustomScrollView(
              slivers: [
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(child: _DemoHeader()),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: MockSmsSelectorCard(
                      samples: _viewModel.samples,
                      selectedSample: _viewModel.selectedSample,
                      canReset: _viewModel.hasAttemptedParse,
                      onSelectSample: _viewModel.selectSample,
                      onParsePressed: _viewModel.parseSelectedSample,
                      onResetPressed: _viewModel.reset,
                    ),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppSpacing.md),
                ),
                if (parseResult == null)
                  const SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    sliver: SliverToBoxAdapter(child: _InitialPromptCard()),
                  )
                else if (parseResult.isFailure)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: ParseFailureCard(result: parseResult),
                    ),
                  )
                else if (confirmedTransaction != null)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: ConfirmedTransactionCard(
                        transaction: confirmedTransaction,
                      ),
                    ),
                  )
                else ...[
                  if (transaction != null)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: ParsedTransactionCard(transaction: transaction),
                      ),
                    ),
                  if (validationResult != null) ...[
                    const SliverToBoxAdapter(
                      child: SizedBox(height: AppSpacing.md),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: ValidationFeedbackCard(
                          validationResult: validationResult,
                          onProceedPressed: transaction == null
                              ? null
                              : () => _openReviewScreen(transaction),
                        ),
                      ),
                    ),
                  ],
                ],
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppSpacing.md),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: TemporaryTransactionsSummaryCard(
                      totalCount: _viewModel.confirmedCount,
                      summaries: _viewModel.currencySummaries,
                    ),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppSpacing.md),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: TemporaryTransactionHistorySection(
                      transactions: _viewModel.confirmedTransactions,
                      onRemoveTransaction:
                          _viewModel.removeConfirmedTransaction,
                      onClearAllPressed: _confirmClearAll,
                    ),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppSpacing.lg),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DemoHeader extends StatelessWidget {
  const _DemoHeader();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            'SMS Parser Demo',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.headlineSmall?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.secondaryContainer,
            borderRadius: const BorderRadius.all(Radius.circular(999)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              'Mock Sandbox',
              style: textTheme.labelMedium?.copyWith(
                color: colorScheme.onSecondaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InitialPromptCard extends StatelessWidget {
  const _InitialPromptCard();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(
              Icons.touch_app_outlined,
              color: colorScheme.primary,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Press "Parse SMS" to extract transaction details and run '
                'validation on the selected mock message.',
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
