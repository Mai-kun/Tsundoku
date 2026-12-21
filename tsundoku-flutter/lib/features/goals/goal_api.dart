import '../../shared/api/api.dart';
import '../../shared/types/dtos.dart';

extension GoalUpdates on TsundokuApi {
  Future<GoalDto> previewGoal(CreateGoalPayload payload) =>
      requestJson<GoalDto>(
        '/api/goals/preview',
        method: 'POST',
        body: payload.toJson(),
        contentType: 'application/json',
        parse: (json) => GoalDto.fromJson(json as Map<String, dynamic>),
      );

  Future<GoalDto> updateGoal(String id, CreateGoalPayload payload) =>
      requestJson<GoalDto>(
        '/api/goals/${Uri.encodeComponent(id)}',
        method: 'PUT',
        body: payload.toJson(),
        contentType: 'application/json',
        parse: (json) => GoalDto.fromJson(json as Map<String, dynamic>),
      );
}
