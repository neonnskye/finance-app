import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/sms_parsing_provenance.dart';
import '../../../../core/theme/app_theme.dart';

/// Categorized visual emphasis for displaying SMS parsing provenance.
enum SmsProvenanceTone { deterministic, learnedTemplate, cloudLlm, fallback }

/// Safe, user-friendly representation of SMS parsing provenance.
///
/// Distinguishes built-in deterministic parsers, approved learned local
/// templates (with safe template/version metadata), and Cloud AI
/// interpretations, while failing safely on missing or malformed provenance.
class SmsParsingProvenanceDisplay {
  /// Creates an [SmsParsingProvenanceDisplay].
  const SmsParsingProvenanceDisplay({
    required this.tone,
    required this.label,
    required this.detail,
    required this.requiresManualReview,
  });

  /// Visual category for icon and accent tint.
  final SmsProvenanceTone tone;

  /// Plain-language source label understandable to ordinary users.
  final String label;

  /// Optional concise non-sensitive secondary explanation (e.g., template
  /// version or manual-review reminder).
  final String detail;

  /// Whether this provenance indicates manual review is required.
  final bool requiresManualReview;

  static final RegExp _safeTemplateIdPattern = RegExp(r'^[A-Za-z0-9._-]+$');

  /// Resolves a safe display model from stored provenance metadata.
  ///
  /// Fail-safe rules:
  /// - Any `llm:` marker in [templateId] is treated as Cloud AI assisted even
  ///   if [parsingSource] was missing or tampered.
  /// - Missing or unrecognized provenance falls back to a neutral label without
  ///   throwing or exposing internal markers.
  /// - Malformed or overly long template identifiers are sanitized/abbreviated
  ///   so internal security identifiers are never exposed raw.
  factory SmsParsingProvenanceDisplay.resolve({
    required SmsParsingSource? parsingSource,
    String? templateId,
    int? templateVersion,
    bool isPendingReview = false,
  }) {
    final bool hasCloudMarker = SmsParsingSource.hasCloudLlmTemplateMarker(
      templateId,
    );
    if (parsingSource == SmsParsingSource.cloudLlm || hasCloudMarker) {
      return SmsParsingProvenanceDisplay(
        tone: SmsProvenanceTone.cloudLlm,
        label: 'Cloud AI assisted',
        detail: isPendingReview
            ? 'Manual review required'
            : 'Reviewed before recording',
        requiresManualReview: true,
      );
    }

    switch (parsingSource) {
      case SmsParsingSource.deterministic:
        return const SmsParsingProvenanceDisplay(
          tone: SmsProvenanceTone.deterministic,
          label: 'Built-in bank parser',
          detail: 'Standard bank SMS rules',
          requiresManualReview: false,
        );
      case SmsParsingSource.learnedTemplate:
        return SmsParsingProvenanceDisplay(
          tone: SmsProvenanceTone.learnedTemplate,
          label: 'Approved local template',
          detail: _formatTemplateMetadata(
            templateId: templateId,
            templateVersion: templateVersion,
          ),
          requiresManualReview: false,
        );
      case SmsParsingSource.openSenderDemo:
        return const SmsParsingProvenanceDisplay(
          tone: SmsProvenanceTone.fallback,
          label: 'Demo SMS parser',
          detail: 'Development preview only',
          requiresManualReview: true,
        );
      case SmsParsingSource.cloudLlm:
        // Handled above.
        return SmsParsingProvenanceDisplay(
          tone: SmsProvenanceTone.cloudLlm,
          label: 'Cloud AI assisted',
          detail: isPendingReview
              ? 'Manual review required'
              : 'Reviewed before recording',
          requiresManualReview: true,
        );
      case null:
        return SmsParsingProvenanceDisplay(
          tone: SmsProvenanceTone.fallback,
          label: 'SMS source unavailable',
          detail: isPendingReview
              ? 'Manual review recommended'
              : 'Recorded from SMS',
          requiresManualReview: isPendingReview,
        );
    }
  }

  static String _formatTemplateMetadata({
    String? templateId,
    int? templateVersion,
  }) {
    final String? safeId = _sanitizeTemplateReference(templateId);
    final String? safeVersion =
        templateVersion != null &&
            templateVersion > 0 &&
            templateVersion < 10000
        ? 'v$templateVersion'
        : null;

    if (safeId != null && safeVersion != null) {
      return 'Template $safeId · $safeVersion';
    }
    if (safeVersion != null) {
      return 'Version $safeVersion';
    }
    if (safeId != null) {
      return 'Template $safeId';
    }
    return 'Approved local pattern';
  }

  static String? _sanitizeTemplateReference(String? rawId) {
    final String trimmed = rawId?.trim() ?? '';
    if (trimmed.isEmpty ||
        SmsParsingSource.hasCloudLlmTemplateMarker(trimmed) ||
        !_safeTemplateIdPattern.hasMatch(trimmed)) {
      return null;
    }
    // Avoid displaying long internal hash/UUID strings verbatim.
    if (trimmed.length > 16) {
      return '${trimmed.substring(0, 12)}...';
    }
    return trimmed;
  }
}

/// Compact read-only badge displaying how an SMS transaction was parsed.
class SmsParsingProvenanceBadge extends StatelessWidget {
  /// Creates an [SmsParsingProvenanceBadge].
  const SmsParsingProvenanceBadge({
    super.key,
    required this.parsingSource,
    this.templateId,
    this.templateVersion,
    this.isPendingReview = false,
  });

  /// Stored SMS parsing source, or `null` if unavailable.
  final SmsParsingSource? parsingSource;

  /// Optional learned template identifier (or `llm:` marker).
  final String? templateId;

  /// Optional learned template version number.
  final int? templateVersion;

  /// Whether the badge is shown in a pending-review flow vs a recorded detail.
  final bool isPendingReview;

  static const Color _cloudLlmAmber = Color(0xFFFBBF24);

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final SmsParsingProvenanceDisplay info =
        SmsParsingProvenanceDisplay.resolve(
          parsingSource: parsingSource,
          templateId: templateId,
          templateVersion: templateVersion,
          isPendingReview: isPendingReview,
        );

    final (IconData icon, Color tint) = switch (info.tone) {
      SmsProvenanceTone.deterministic => (
        Icons.verified_outlined,
        AppColors.lime,
      ),
      SmsProvenanceTone.learnedTemplate => (
        Icons.auto_fix_high_outlined,
        AppColors.skyBlue,
      ),
      SmsProvenanceTone.cloudLlm => (
        Icons.auto_awesome_outlined,
        _cloudLlmAmber,
      ),
      SmsProvenanceTone.fallback => (
        Icons.info_outline_rounded,
        colorScheme.onSurfaceVariant,
      ),
    };

    final String labelText = '${info.label} · ${info.detail}';

    return Semantics(
      container: true,
      label: labelText,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: tint.withValues(alpha: 0.14),
          shape: StadiumBorder(
            side: BorderSide(color: tint.withValues(alpha: 0.4)),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 14, color: tint)),
              const SizedBox(width: 5),
              Flexible(
                child: ExcludeSemantics(
                  child: Text(
                    labelText,
                    style: textTheme.labelSmall?.copyWith(
                      color: tint,
                      fontWeight: FontWeight.w600,
                    ),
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
