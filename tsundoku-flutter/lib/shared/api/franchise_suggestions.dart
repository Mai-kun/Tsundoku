import 'api.dart';

class FranchiseSuggestion {
  const FranchiseSuggestion({
    required this.id,
    required this.targetFranchiseId,
    required this.memberTitles,
    required this.matchConfidence,
    required this.evidenceSummary,
  });

  final String id;
  final String? targetFranchiseId;
  final List<String> memberTitles;
  final int matchConfidence;
  final String evidenceSummary;

  factory FranchiseSuggestion.fromJson(Map<String, dynamic> json) =>
      FranchiseSuggestion(
        id: json['id'] as String,
        targetFranchiseId: json['targetFranchiseId'] as String?,
        memberTitles: List.unmodifiable(
          (json['memberTitles'] as List?)?.whereType<String>() ??
              const <String>[],
        ),
        matchConfidence: (json['matchConfidence'] as num).toInt(),
        evidenceSummary: json['evidenceSummary'] as String,
      );
}

extension FranchiseSuggestionsApi on TsundokuApi {
  Future<List<FranchiseSuggestion>> getFranchiseSuggestions() =>
      requestJson<List<FranchiseSuggestion>>(
        '/api/franchises/suggestions',
        trackActivity: false,
        parse: (json) => ((json as Map<String, dynamic>)['suggestions'] as List)
            .map(
              (item) =>
                  FranchiseSuggestion.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
      );

  Future<void> postFranchiseSuggestionVerdict(
    String id, {
    required bool accept,
  }) {
    final action = accept ? 'accept' : 'dismiss';
    return requestVoid(
      '/api/franchises/suggestions/${Uri.encodeComponent(id)}/$action',
      method: 'POST',
    );
  }
}
