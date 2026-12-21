import 'package:material_ui/material_ui.dart';

import '../../shared/api/jobs_client.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';

class JobCancellationNotice extends StatelessWidget {
  const JobCancellationNotice({
    super.key,
    required this.request,
    required this.t,
    required this.onRetry,
  });

  final JobCancellation request;
  final Translations t;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final labels = t.jobsFlow;
    final reason = switch (request.status) {
      null => labels.noResponse,
      401 || 403 => labels.denied,
      404 => labels.jobGone,
      final int status => labels.rejected(status: status),
    };
    final message = switch (request.stage) {
      JobCancelStage.sending => labels.sending,
      JobCancelStage.requested => labels.requested,
      JobCancelStage.unverified => '$reason ${labels.unverified}',
      JobCancelStage.retryable => reason,
    };
    final retry = request.stage == JobCancelStage.retryable;
    final failed = retry || request.stage == JobCancelStage.unverified;
    return Padding(
      padding: const EdgeInsets.only(top: Workspace.related),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: failed ? theme.warningText : theme.textSecondary,
              ),
            ),
          ),
          if (retry) TextButton(onPressed: onRetry, child: Text(labels.retry)),
        ],
      ),
    );
  }
}
